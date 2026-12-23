import fs from "node:fs";
import path from "node:path";

import { assemblePlugins, loadBundleManifest } from "../../../scripts/plugin-bundles/assembler.ts";
import type { FsPort, GitPort } from "../../../scripts/plugin-bundles/ports.ts";
import type { PluginTreeDigest, TreeFileInput } from "../../../scripts/plugin-bundles/tree-digest.ts";
import { computePluginTreeDigest, diffPluginDigests } from "../../../scripts/plugin-bundles/tree-digest.ts";
import type { DistStampSpec, GitPublishPort } from "./dist-publisher.ts";
import {
  DEFAULT_DIST_AUTHOR_EMAIL,
  DEFAULT_DIST_AUTHOR_NAME,
  prependChangelogEntry,
  publishDistRelease,
  stampPluginVersion,
} from "./dist-publisher.ts";
import type {
  MarketplaceCatalogDocument,
  PluginManifestForProjection,
} from "./marketplace-projector.ts";
import { projectMarketplaceCatalog } from "./marketplace-projector.ts";
import type {
  BumpLevel,
  ChangelogFragment,
  PlannedPluginRelease,
  PluginManifestSnapshot,
} from "./release-planner.ts";
import { planRelease } from "./release-planner.ts";

const FRONTMATTER_BUMP_RE = /^---\r?\n([\s\S]*?)\r?\n---\r?\n?([\s\S]*)$/u;
const BUMP_LINE_RE = /^bump:\s*(none|patch|minor|major)\s*$/mu;
const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;

export interface DistReleasePipelineDeps {
  readonly fsPort: FsPort;
  readonly gitPort: GitPort;
  readonly publishPort: GitPublishPort;
  readonly deleteFile: (relPath: string) => void;
  readonly ensureRefFetched?: ((remote: string, sha: string) => void) | undefined;
}

export interface DistReleasePipelineOptions {
  readonly distDir: string;
  readonly date: string;
  readonly bootstrapDist: boolean;
  readonly bootstrapOnly?: boolean | undefined;
  readonly remote?: string | undefined;
  readonly authorName?: string | undefined;
  readonly authorEmail?: string | undefined;
}

export interface DistReleasePipelineResult {
  readonly mode: "fallback-no-dist" | "bootstrapped" | "released" | "no-changes";
  readonly distSha: string | null;
  readonly releasedCount: number;
  readonly stdout: string;
  readonly stderr: string;
}

const compareCodePoints = (a: string, b: string): number => {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
};

const parseFragmentFile = (
  plugin: string,
  relPath: string,
  content: string,
): ChangelogFragment | null => {
  const match = FRONTMATTER_BUMP_RE.exec(content);
  if (!match) {
    return null;
  }
  const frontmatter = match[1] ?? "";
  const body = (match[2] ?? "").trim();
  const bumpMatch = BUMP_LINE_RE.exec(frontmatter);
  if (!bumpMatch) {
    return null;
  }
  const bump = bumpMatch[1] as BumpLevel;
  return Object.freeze({ plugin, path: relPath, bump, body });
};

const loadPendingFragments = (
  fsPort: FsPort,
  pluginSet: ReadonlySet<string>,
): { readonly valid: readonly ChangelogFragment[]; readonly skipped: readonly string[] } => {
  if (!fsPort.exists(".changes")) {
    return { valid: [], skipped: [] };
  }
  const allFiles = fsPort.listFiles(".changes");
  const skippedSet = new Set<string>();
  const parsed: ChangelogFragment[] = [];

  for (const relPath of allFiles) {
    const parts = relPath.split("/");
    const plugin = parts[1] ?? "";
    if (!pluginSet.has(plugin)) {
      continue;
    }
    const fragment = parseFragmentFile(plugin, relPath, fsPort.readTextFile(relPath));
    if (fragment) {
      parsed.push(fragment);
    } else {
      skippedSet.add(plugin);
    }
  }

  const valid = parsed.filter((item) => !skippedSet.has(item.plugin));
  const skipped = [...skippedSet].sort(compareCodePoints);
  return { valid, skipped };
};

const readPluginManifests = (
  fsPort: FsPort,
  plugins: readonly string[],
): {
  readonly snapshots: ReadonlyMap<string, PluginManifestSnapshot>;
  readonly full: ReadonlyMap<string, PluginManifestForProjection>;
} => {
  const snapshots = new Map<string, PluginManifestSnapshot>();
  const full = new Map<string, PluginManifestForProjection>();
  for (const plugin of plugins) {
    const manifestRel = `plugins/${plugin}/.claude-plugin/plugin.json`;
    const parsed = JSON.parse(fsPort.readTextFile(manifestRel)) as PluginManifestForProjection;
    snapshots.set(plugin, { name: parsed.name, version: parsed.version });
    full.set(plugin, parsed);
  }
  return { snapshots, full };
};

const computeAssembledDigests = (
  fsPort: FsPort,
  distDir: string,
  plugins: readonly string[],
): ReadonlyMap<string, PluginTreeDigest> => {
  const digests = new Map<string, PluginTreeDigest>();
  for (const plugin of plugins) {
    const prefix = `${distDir}/plugins/${plugin}/`;
    const files: TreeFileInput[] = [];
    for (const fileRel of fsPort.listFiles(`${distDir}/plugins/${plugin}`)) {
      const stat = fsPort.lstat(fileRel);
      if (!stat?.isFile) {
        continue;
      }
      const relPath = fileRel.startsWith(prefix) ? fileRel.slice(prefix.length) : fileRel;
      files.push({
        relPath,
        executable: (stat.mode & 0o111) !== 0,
        content: fsPort.readFile(fileRel),
      });
    }
    digests.set(plugin, computePluginTreeDigest(plugin, files));
  }
  return digests;
};

const readPinnedCatalogShas = (fsPort: FsPort): ReadonlyMap<string, string> => {
  const catalogPath = ".claude-plugin/marketplace.json";
  const pinned = new Map<string, string>();
  if (!fsPort.exists(catalogPath)) {
    return pinned;
  }
  const catalog = JSON.parse(fsPort.readTextFile(catalogPath)) as MarketplaceCatalogDocument;
  for (const entry of catalog.plugins) {
    if (typeof entry.source !== "object" || entry.source === null) {
      continue;
    }
    const src = entry.source as { source?: unknown; sha?: unknown };
    if (src.source === "git-subdir" && typeof src.sha === "string" && SHA_40_HEX_RE.test(src.sha)) {
      pinned.set(entry.name, src.sha);
    }
  }
  return pinned;
};

const groupPluginsByBaselineRef = (
  pluginNames: readonly string[],
  pinnedShas: ReadonlyMap<string, string>,
  fallbackDistSha: string,
): ReadonlyMap<string, readonly string[]> => {
  const byRef = new Map<string, string[]>();
  for (const plugin of pluginNames) {
    const refSha = pinnedShas.get(plugin) ?? fallbackDistSha;
    const list = byRef.get(refSha);
    if (list) {
      list.push(plugin);
    } else {
      byRef.set(refSha, [plugin]);
    }
  }
  return byRef;
};

const collectTreeFilesAtRef = (
  gitPort: GitPort,
  refSha: string,
  wantedPlugins: ReadonlySet<string>,
): ReadonlyMap<string, TreeFileInput[]> => {
  const entries = gitPort.listTreeAtRef(refSha, "plugins");
  const byPlugin = new Map<string, TreeFileInput[]>();
  for (const entry of entries) {
    const parts = entry.relPath.split("/");
    const plugin = parts[1] ?? "";
    if (parts.length < 3 || parts[0] !== "plugins" || !wantedPlugins.has(plugin)) {
      continue;
    }
    const content = gitPort.readBlobAtRef(refSha, entry.relPath);
    if (content === null) {
      continue;
    }
    const item: TreeFileInput = {
      relPath: parts.slice(2).join("/"),
      executable: entry.mode === "100755",
      content,
    };
    const existing = byPlugin.get(plugin);
    if (existing) {
      existing.push(item);
    } else {
      byPlugin.set(plugin, [item]);
    }
  }
  return byPlugin;
};

const computePriorDistDigests = (
  deps: DistReleasePipelineDeps,
  remote: string,
  pluginNames: readonly string[],
  fallbackDistSha: string,
): ReadonlyMap<string, PluginTreeDigest> => {
  const pinnedShas = readPinnedCatalogShas(deps.fsPort);
  const byRef = groupPluginsByBaselineRef(pluginNames, pinnedShas, fallbackDistSha);
  const digests = new Map<string, PluginTreeDigest>();

  for (const [refSha, plugins] of byRef) {
    deps.ensureRefFetched?.(remote, refSha);
    const byPlugin = collectTreeFilesAtRef(deps.gitPort, refSha, new Set(plugins));
    for (const [plugin, files] of byPlugin) {
      digests.set(plugin, computePluginTreeDigest(plugin, files));
    }
  }
  return digests;
};

const combineReleaseChangelogBody = (release: PlannedPluginRelease): string => {
  if (release.autoChangelogEntry !== null) {
    return release.autoChangelogEntry;
  }
  const bodies = release.fragments
    .filter((f) => f.bump !== "none")
    .map((f) => f.body.trim())
    .filter((b) => b.length > 0);
  return bodies.join("\n\n");
};

const formatReleaseReportLine = (release: PlannedPluginRelease): string => {
  if (release.fragments.length > 0) {
    const paths = release.fragments.map((f) => f.path).join(" ");
    return `${release.plugin}: ${release.oldVersion} -> ${release.newVersion} (${release.bump}) from ${release.fragments.length} fragment(s): ${paths}`;
  }
  const cause =
    release.changedCanonicals.length > 0 ? release.changedCanonicals.join(" ") : "assembled-output";
  return `${release.plugin}: ${release.oldVersion} -> ${release.newVersion} (${release.bump}) from 0 fragment(s): ${cause}`;
};

const updateCatalogGitSubdirEntries = (
  fsPort: FsPort,
  releases: readonly PlannedPluginRelease[],
  fullManifests: ReadonlyMap<string, PluginManifestForProjection>,
  newDistSha: string,
): void => {
  const catalogPath = ".claude-plugin/marketplace.json";
  if (!fsPort.exists(catalogPath)) {
    return;
  }
  const catalog = JSON.parse(fsPort.readTextFile(catalogPath)) as MarketplaceCatalogDocument;
  const releasedShas = new Map<string, string>();
  const updatedManifests = new Map<string, PluginManifestForProjection>(fullManifests);

  for (const release of releases) {
    const entry = catalog.plugins.find((item) => item.name === release.plugin);
    const isGitSubdir =
      entry !== undefined &&
      typeof entry.source === "object" &&
      entry.source !== null &&
      (entry.source as { source?: unknown }).source === "git-subdir";
    if (!isGitSubdir) {
      continue;
    }
    const manifest = fullManifests.get(release.plugin);
    if (manifest) {
      updatedManifests.set(release.plugin, { ...manifest, version: release.newVersion });
      releasedShas.set(release.plugin, newDistSha);
    }
  }

  if (releasedShas.size === 0) {
    return;
  }
  const projected = projectMarketplaceCatalog(catalog, updatedManifests, releasedShas);
  fsPort.writeFile(
    catalogPath,
    new TextEncoder().encode(`${JSON.stringify(projected, null, 2)}\n`),
  );
};

const stampSourceFilesAndConsumeFragments = (
  deps: DistReleasePipelineDeps,
  specs: readonly DistStampSpec[],
  consumedFragmentPaths: readonly string[],
  date: string,
): void => {
  for (const spec of specs) {
    const manifestRel = `plugins/${spec.plugin}/.claude-plugin/plugin.json`;
    const changelogRel = `plugins/${spec.plugin}/CHANGELOG.md`;
    const updatedManifest = stampPluginVersion(
      deps.fsPort.readTextFile(manifestRel),
      spec.oldVersion,
      spec.newVersion,
    );
    const updatedChangelog = prependChangelogEntry(
      deps.fsPort.readTextFile(changelogRel),
      spec.newVersion,
      date,
      spec.changelogBody,
    );
    deps.fsPort.writeFile(manifestRel, new TextEncoder().encode(updatedManifest));
    deps.fsPort.writeFile(changelogRel, new TextEncoder().encode(updatedChangelog));
  }
  for (const relPath of consumedFragmentPaths) {
    deps.deleteFile(relPath);
  }
};

const formatSkippedStderr = (skipped: readonly string[]): string => {
  if (skipped.length === 0) {
    return "";
  }
  const lines = skipped.map(
    (name) =>
      `release-plugins.sh: skipped ${name}: a fragment under .changes/${name} failed validation; its fragments stay until fixed.`,
  );
  return `${lines.join("\n")}\n`;
};

const consumeNoneOnlyFragments = (
  deps: DistReleasePipelineDeps,
  noneOnly: readonly { readonly fragments: readonly ChangelogFragment[] }[],
): void => {
  for (const item of noneOnly) {
    for (const fragment of item.fragments) {
      deps.deleteFile(fragment.path);
    }
  }
};

const bootstrapDistBranch = (
  deps: DistReleasePipelineDeps,
  options: DistReleasePipelineOptions,
  remote: string,
  pluginCount: number,
): DistReleasePipelineResult => {
  const published = publishDistRelease(deps.publishPort, {
    distDir: options.distDir,
    date: options.date,
    remote,
    allowBootstrap: true,
    releases: [],
    authorName: options.authorName ?? DEFAULT_DIST_AUTHOR_NAME,
    authorEmail: options.authorEmail ?? DEFAULT_DIST_AUTHOR_EMAIL,
  });
  return {
    mode: "bootstrapped",
    distSha: published.distSha,
    releasedCount: 0,
    stdout: `Bootstrapped refs/heads/dist at ${published.distSha} (${pluginCount} plugins).\n`,
    stderr: "",
  };
};

export const runDistReleasePipeline = (
  deps: DistReleasePipelineDeps,
  options: DistReleasePipelineOptions,
): DistReleasePipelineResult => {
  const remote = options.remote ?? "origin";
  const priorDistSha = deps.publishPort.getRemoteRefSha(remote, "dist");

  if (priorDistSha === null && !options.bootstrapDist) {
    return {
      mode: "fallback-no-dist",
      distSha: null,
      releasedCount: 0,
      stdout: "",
      stderr: "",
    };
  }

  if (priorDistSha !== null && options.bootstrapOnly) {
    return {
      mode: "no-changes",
      distSha: priorDistSha,
      releasedCount: 0,
      stdout: `refs/heads/dist already exists at ${priorDistSha}; bootstrap-dist skipped while rebuild=false.\n`,
      stderr: "",
    };
  }

  const assembled = assemblePlugins(deps.fsPort, { outDir: options.distDir, git: deps.gitPort });
  const pluginNames = assembled.plugins.map((item) => item.plugin).sort(compareCodePoints);

  if (priorDistSha === null) {
    return bootstrapDistBranch(deps, options, remote, pluginNames.length);
  }

  const { manifest } = loadBundleManifest(deps.fsPort);
  const { snapshots, full } = readPluginManifests(deps.fsPort, pluginNames);
  const { valid: fragments, skipped } = loadPendingFragments(deps.fsPort, new Set(pluginNames));
  const assembledDigests = computeAssembledDigests(deps.fsPort, options.distDir, pluginNames);
  const priorDigests = computePriorDistDigests(deps, remote, pluginNames, priorDistSha);
  const digestDiffs = diffPluginDigests(assembledDigests, priorDigests, manifest);

  const plan = planRelease({ fragments, digestDiffs, currentManifests: snapshots });
  const stderr = formatSkippedStderr(skipped);
  const noneLines = plan.noneOnly.map(
    (item) =>
      `${item.plugin}: no release; deleted ${item.fragments.length} bump: none fragment(s): ${item.fragments.map((f) => f.path).join(" ")}`,
  );

  if (plan.releases.length === 0) {
    consumeNoneOnlyFragments(deps, plan.noneOnly);
    return {
      mode: "no-changes",
      distSha: priorDistSha,
      releasedCount: 0,
      stdout: noneLines.length > 0 ? `${noneLines.join("\n")}\n` : "",
      stderr,
    };
  }

  const specs: DistStampSpec[] = plan.releases.map((release) => ({
    plugin: release.plugin,
    oldVersion: release.oldVersion,
    newVersion: release.newVersion,
    changelogBody: combineReleaseChangelogBody(release),
  }));

  const published = publishDistRelease(deps.publishPort, {
    distDir: options.distDir,
    date: options.date,
    remote,
    releases: specs,
    authorName: options.authorName ?? DEFAULT_DIST_AUTHOR_NAME,
    authorEmail: options.authorEmail ?? DEFAULT_DIST_AUTHOR_EMAIL,
  });

  const consumedPaths = [
    ...plan.releases.flatMap((r) => r.fragments.map((f) => f.path)),
    ...plan.noneOnly.flatMap((n) => n.fragments.map((f) => f.path)),
  ];
  stampSourceFilesAndConsumeFragments(deps, specs, consumedPaths, options.date);
  updateCatalogGitSubdirEntries(deps.fsPort, plan.releases, full, published.distSha);

  const reportLines = [...plan.releases.map(formatReleaseReportLine), ...noneLines];
  return {
    mode: "released",
    distSha: published.distSha,
    releasedCount: plan.releases.length,
    stdout: `${reportLines.join("\n")}\n`,
    stderr,
  };
};

const assertConfinedDeletionPath = (repoRoot: string, relPath: string): string => {
  if (relPath.startsWith("/") || /^[A-Za-z]:/u.test(relPath) || relPath.includes("\\")) {
    throw new Error(`Refusing non-relative deletion path: ${relPath}`);
  }
  const normalizedRoot = path.resolve(repoRoot);
  const absPath = path.resolve(normalizedRoot, relPath);
  const rel = path.relative(normalizedRoot, absPath);
  if (rel === "" || rel.startsWith("..") || path.isAbsolute(rel)) {
    throw new Error(`Refusing deletion path outside repoRoot: ${relPath}`);
  }
  let current = normalizedRoot;
  for (const segment of rel.split(path.sep).filter(Boolean)) {
    current = path.join(current, segment);
    if (!fs.existsSync(current)) {
      break;
    }
    if (fs.lstatSync(current).isSymbolicLink()) {
      throw new Error(`Refusing deletion through symbolic link segment: ${relPath}`);
    }
  }
  return absPath;
};

export const createRepoFileDeleter =
  (repoRoot: string): ((relPath: string) => void) =>
  (relPath: string): void => {
    const absPath = assertConfinedDeletionPath(repoRoot, relPath);
    if (fs.existsSync(absPath)) {
      fs.unlinkSync(absPath);
    }
  };
