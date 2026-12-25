import fs from "node:fs";
import path from "node:path";

import type {
  FsPort,
  GitPort,
  PluginTreeDigest,
  TreeFileInput,
} from "../../scripts/plugin-bundles.ts";
import {
  assemblePlugins,
  computePluginTreeDigest,
  diffPluginDigests,
  loadBundleManifest,
} from "../../scripts/plugin-bundles.ts";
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
import type { PlannedPluginRelease, PluginManifestSnapshot } from "./release-planner.ts";
import { planRelease } from "./release-planner.ts";

const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;
const RELEASED_LINE_RE = /^([^:]+): ([^ ]+) -> ([^ ]+) \(([a-z]+)\)/u;
const BUMP_NONE_LINE_RE = /^([^:]+): no release; deleted \d+ bump: none fragment\(s\):/u;
const SKIPPED_LINE_RE = /^release-plugins\.sh: skipped ([^:]+):/u;

export interface FragmentReleaseResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
}

export interface DistReleasePipelineDeps {
  readonly fsPort: FsPort;
  readonly gitPort: GitPort;
  readonly publishPort: GitPublishPort;
  readonly deleteFile: (relPath: string) => void;
  readonly ensureRefFetched?:
    | ((remote: string, sha: string, distTipSha: string) => void)
    | undefined;
  readonly runFragmentReleaser?: ((date: string) => FragmentReleaseResult) | undefined;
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
  readonly mode:
    | "fallback-no-dist"
    | "fallback-unpinned"
    | "bootstrapped"
    | "released"
    | "no-changes";
  readonly distSha: string | null;
  readonly releasedCount: number;
  readonly stdout: string;
  readonly stderr: string;
}

interface ParsedFragmentRun {
  readonly released: ReadonlyMap<string, { readonly newVersion: string; readonly line: string }>;
  readonly noneLines: readonly string[];
  readonly skipped: ReadonlySet<string>;
  readonly stderr: string;
}

interface CatalogPinState {
  readonly hasUnpinnedEntries: boolean;
  readonly pinnedShas: ReadonlyMap<string, string>;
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

const parseSkippedPlugins = (stderr: string): ReadonlySet<string> => {
  const skipped = new Set<string>();
  for (const rawLine of stderr.split(/\r?\n/u)) {
    const skipMatch = SKIPPED_LINE_RE.exec(rawLine);
    if (skipMatch?.[1]) {
      skipped.add(skipMatch[1]);
    }
  }
  return skipped;
};

const parseFragmentRunOutput = (result: FragmentReleaseResult): ParsedFragmentRun => {
  if (result.status !== 0) {
    const detail = result.stderr.trim() || result.stdout.trim() || `exit ${result.status}`;
    throw new Error(`Fragment release step failed: ${detail}`);
  }
  const released = new Map<string, { readonly newVersion: string; readonly line: string }>();
  const noneLines: string[] = [];
  for (const rawLine of result.stdout.split(/\r?\n/u)) {
    const rel = RELEASED_LINE_RE.exec(rawLine);
    if (rel?.[1] && rel[3]) {
      released.set(rel[1], { newVersion: rel[3], line: rawLine });
      continue;
    }
    if (BUMP_NONE_LINE_RE.test(rawLine)) {
      noneLines.push(rawLine);
    }
  }
  return {
    released,
    noneLines,
    skipped: parseSkippedPlugins(result.stderr),
    stderr: result.stderr,
  };
};

const readCatalogPinState = (fsPort: FsPort): CatalogPinState => {
  const catalogPath = ".claude-plugin/marketplace.json";
  const pinnedShas = new Map<string, string>();
  if (!fsPort.exists(catalogPath)) {
    return { hasUnpinnedEntries: false, pinnedShas };
  }
  const catalog = JSON.parse(fsPort.readTextFile(catalogPath)) as MarketplaceCatalogDocument;
  let hasUnpinnedEntries = false;
  for (const entry of catalog.plugins) {
    const src =
      typeof entry.source === "object" && entry.source !== null
        ? (entry.source as { source?: unknown; sha?: unknown })
        : null;
    if (
      src !== null &&
      src.source === "git-subdir" &&
      typeof src.sha === "string" &&
      SHA_40_HEX_RE.test(src.sha)
    ) {
      pinnedShas.set(entry.name, src.sha);
    } else {
      hasUnpinnedEntries = true;
    }
  }
  return { hasUnpinnedEntries, pinnedShas };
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

const groupPluginsByPinnedRef = (
  pluginNames: readonly string[],
  pinnedShas: ReadonlyMap<string, string>,
): ReadonlyMap<string, readonly string[]> => {
  const byRef = new Map<string, string[]>();
  for (const plugin of pluginNames) {
    const refSha = pinnedShas.get(plugin);
    if (refSha === undefined) {
      continue;
    }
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
  const entries = gitPort.listTreeAtRef(refSha, "plugins").filter((entry) => {
    const parts = entry.relPath.split("/");
    const plugin = parts[1] ?? "";
    return parts.length >= 3 && parts[0] === "plugins" && wantedPlugins.has(plugin);
  });
  const batchBlobs =
    gitPort.readBlobsByOid === undefined
      ? null
      : gitPort.readBlobsByOid(entries.map((entry) => entry.oid));
  const byPlugin = new Map<string, TreeFileInput[]>();
  for (const entry of entries) {
    const parts = entry.relPath.split("/");
    const plugin = parts[1] ?? "";
    const content =
      batchBlobs === null
        ? gitPort.readBlobAtRef(refSha, entry.relPath)
        : (batchBlobs.get(entry.oid) ?? null);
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

const collectPriorBaselineTrees = (
  deps: DistReleasePipelineDeps,
  remote: string,
  pluginNames: readonly string[],
  pinnedShas: ReadonlyMap<string, string>,
  distTipSha: string,
): ReadonlyMap<string, readonly TreeFileInput[]> => {
  const byRef = groupPluginsByPinnedRef(pluginNames, pinnedShas);
  const trees = new Map<string, readonly TreeFileInput[]>();
  for (const [refSha, plugins] of byRef) {
    deps.ensureRefFetched?.(remote, refSha, distTipSha);
    const byPlugin = collectTreeFilesAtRef(deps.gitPort, refSha, new Set(plugins));
    for (const [plugin, files] of byPlugin) {
      trees.set(plugin, files);
    }
  }
  return trees;
};

const restoreSkippedPluginsInDist = (
  fsPort: FsPort,
  distDir: string,
  skippedPlugins: readonly string[],
  priorTrees: ReadonlyMap<string, readonly TreeFileInput[]>,
): void => {
  for (const plugin of skippedPlugins) {
    const pluginDistDir = `${distDir}/plugins/${plugin}`;
    fsPort.removeDir(pluginDistDir);
    const priorFiles = priorTrees.get(plugin);
    if (priorFiles === undefined) {
      continue;
    }
    for (const file of priorFiles) {
      fsPort.writeFile(
        `${pluginDistDir}/${file.relPath}`,
        file.content,
        file.executable ? 0o755 : 0o644,
      );
    }
  }
};

const formatAutoReleaseLine = (release: PlannedPluginRelease): string => {
  const cause =
    release.changedCanonicals.length > 0 ? release.changedCanonicals.join(" ") : "assembled-output";
  return `${release.plugin}: ${release.oldVersion} -> ${release.newVersion} (${release.bump}) from 0 fragment(s): ${cause}`;
};

const updateCatalogGitSubdirEntries = (
  fsPort: FsPort,
  releasedVersions: ReadonlyMap<string, string>,
  fullManifests: ReadonlyMap<string, PluginManifestForProjection>,
  newDistSha: string,
): void => {
  const catalogPath = ".claude-plugin/marketplace.json";
  if (!fsPort.exists(catalogPath) || releasedVersions.size === 0) {
    return;
  }
  const catalog = JSON.parse(fsPort.readTextFile(catalogPath)) as MarketplaceCatalogDocument;
  const releasedShas = new Map<string, string>();
  const updatedManifests = new Map<string, PluginManifestForProjection>(fullManifests);

  for (const [plugin, newVersion] of releasedVersions) {
    const manifest = fullManifests.get(plugin);
    if (manifest) {
      updatedManifests.set(plugin, { ...manifest, version: newVersion });
      releasedShas.set(plugin, newDistSha);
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

const stampAutoReleaseSourceFiles = (
  fsPort: FsPort,
  specs: readonly DistStampSpec[],
  date: string,
): void => {
  for (const spec of specs) {
    const manifestRel = `plugins/${spec.plugin}/.claude-plugin/plugin.json`;
    const changelogRel = `plugins/${spec.plugin}/CHANGELOG.md`;
    const updatedManifest = stampPluginVersion(
      fsPort.readTextFile(manifestRel),
      spec.oldVersion,
      spec.newVersion,
    );
    const updatedChangelog = prependChangelogEntry(
      fsPort.readTextFile(changelogRel),
      spec.newVersion,
      date,
      spec.changelogBody,
    );
    fsPort.writeFile(manifestRel, new TextEncoder().encode(updatedManifest));
    fsPort.writeFile(changelogRel, new TextEncoder().encode(updatedChangelog));
  }
};

const bootstrapDistBranch = (
  deps: DistReleasePipelineDeps,
  options: DistReleasePipelineOptions,
  remote: string,
  pluginCount: number,
  isRefresh: boolean,
): DistReleasePipelineResult => {
  const published = publishDistRelease(deps.publishPort, {
    distDir: options.distDir,
    date: options.date,
    remote,
    allowBootstrap: true,
    allowBootstrapRefresh: isRefresh,
    ...(isRefresh
      ? { commitMessage: `chore(dist): refresh pre-cutover assembled plugins (${options.date})` }
      : {}),
    releases: [],
    authorName: options.authorName ?? DEFAULT_DIST_AUTHOR_NAME,
    authorEmail: options.authorEmail ?? DEFAULT_DIST_AUTHOR_EMAIL,
  });
  const verb = isRefresh ? "Refreshed" : "Bootstrapped";
  return {
    mode: "bootstrapped",
    distSha: published.distSha,
    releasedCount: 0,
    stdout: `${verb} refs/heads/dist at ${published.distSha} (${pluginCount} plugins).\n`,
    stderr: "",
  };
};

const buildPriorDigestsForCandidates = (
  candidates: readonly string[],
  priorTrees: ReadonlyMap<string, readonly TreeFileInput[]>,
): ReadonlyMap<string, PluginTreeDigest> => {
  const digests = new Map<string, PluginTreeDigest>();
  for (const plugin of candidates) {
    const files = priorTrees.get(plugin);
    if (files !== undefined) {
      digests.set(plugin, computePluginTreeDigest(plugin, files));
    }
  }
  return digests;
};

const filterSnapshots = (
  snapshots: ReadonlyMap<string, PluginManifestSnapshot>,
  candidates: readonly string[],
): ReadonlyMap<string, PluginManifestSnapshot> => {
  const filtered = new Map<string, PluginManifestSnapshot>();
  for (const plugin of candidates) {
    const snap = snapshots.get(plugin);
    if (snap) {
      filtered.set(plugin, snap);
    }
  }
  return filtered;
};

const formatCombinedStdout = (
  fragmentLines: readonly string[],
  autoReleases: readonly PlannedPluginRelease[],
  noneLines: readonly string[],
): string => {
  const lines = [...fragmentLines, ...autoReleases.map(formatAutoReleaseLine), ...noneLines];
  return lines.length > 0 ? `${lines.join("\n")}\n` : "";
};

const planAndPublishReleases = (
  deps: DistReleasePipelineDeps,
  options: DistReleasePipelineOptions,
  remote: string,
  priorDistSha: string,
  pinnedShas: ReadonlyMap<string, string>,
): DistReleasePipelineResult => {
  const fragRun = deps.runFragmentReleaser
    ? parseFragmentRunOutput(deps.runFragmentReleaser(options.date))
    : {
        released: new Map<string, { readonly newVersion: string; readonly line: string }>(),
        noneLines: [] as readonly string[],
        skipped: new Set<string>(),
        stderr: "",
      };

  const assembled = assemblePlugins(deps.fsPort, { outDir: options.distDir, git: deps.gitPort });
  const pluginNames = assembled.plugins.map((item) => item.plugin).sort(compareCodePoints);
  const pluginSet = new Set(pluginNames);
  const { manifest } = loadBundleManifest(deps.fsPort);
  const { snapshots, full } = readPluginManifests(deps.fsPort, pluginNames);

  const skippedPlugins = pluginNames.filter((name) => fragRun.skipped.has(name));
  const candidatePlugins = pluginNames.filter(
    (name) => !fragRun.skipped.has(name) && !fragRun.released.has(name),
  );
  const baselineTargets = [...new Set([...candidatePlugins, ...skippedPlugins])];
  const priorTrees = collectPriorBaselineTrees(
    deps,
    remote,
    baselineTargets,
    pinnedShas,
    priorDistSha,
  );
  restoreSkippedPluginsInDist(deps.fsPort, options.distDir, skippedPlugins, priorTrees);

  const assembledDigests = computeAssembledDigests(deps.fsPort, options.distDir, candidatePlugins);
  const priorDigests = buildPriorDigestsForCandidates(candidatePlugins, priorTrees);
  const digestDiffs = diffPluginDigests(assembledDigests, priorDigests, manifest);
  const plan = planRelease({
    fragments: [],
    digestDiffs,
    currentManifests: filterSnapshots(snapshots, candidatePlugins),
  });

  const fragmentPluginReleases: string[] = [];
  const fragmentLines: string[] = [];
  const releasedVersions = new Map<string, string>();
  for (const [name, info] of fragRun.released) {
    fragmentLines.push(info.line);
    if (pluginSet.has(name)) {
      fragmentPluginReleases.push(name);
      releasedVersions.set(name, info.newVersion);
    }
  }
  for (const autoRel of plan.releases) {
    releasedVersions.set(autoRel.plugin, autoRel.newVersion);
  }

  const totalReleased = fragRun.released.size + plan.releases.length;
  const stdout = formatCombinedStdout(fragmentLines, plan.releases, fragRun.noneLines);

  if (fragmentPluginReleases.length === 0 && plan.releases.length === 0) {
    return {
      mode: totalReleased > 0 ? "released" : "no-changes",
      distSha: priorDistSha,
      releasedCount: totalReleased,
      stdout,
      stderr: fragRun.stderr,
    };
  }

  const autoSpecs: DistStampSpec[] = plan.releases.map((release) => ({
    plugin: release.plugin,
    oldVersion: release.oldVersion,
    newVersion: release.newVersion,
    changelogBody: release.autoChangelogEntry ?? "",
  }));

  const published = publishDistRelease(deps.publishPort, {
    distDir: options.distDir,
    date: options.date,
    remote,
    releases: autoSpecs,
    preStampedPlugins: fragmentPluginReleases,
    authorName: options.authorName ?? DEFAULT_DIST_AUTHOR_NAME,
    authorEmail: options.authorEmail ?? DEFAULT_DIST_AUTHOR_EMAIL,
  });

  stampAutoReleaseSourceFiles(deps.fsPort, autoSpecs, options.date);
  updateCatalogGitSubdirEntries(deps.fsPort, releasedVersions, full, published.distSha);

  return {
    mode: "released",
    distSha: published.distSha,
    releasedCount: totalReleased,
    stdout,
    stderr: fragRun.stderr,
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

  if (priorDistSha === null) {
    const assembled = assemblePlugins(deps.fsPort, { outDir: options.distDir, git: deps.gitPort });
    return bootstrapDistBranch(deps, options, remote, assembled.plugins.length, false);
  }

  const pinState = readCatalogPinState(deps.fsPort);
  if (pinState.hasUnpinnedEntries) {
    if (options.bootstrapDist) {
      const assembled = assemblePlugins(deps.fsPort, {
        outDir: options.distDir,
        git: deps.gitPort,
      });
      return bootstrapDistBranch(deps, options, remote, assembled.plugins.length, true);
    }
    return {
      mode: "fallback-unpinned",
      distSha: null,
      releasedCount: 0,
      stdout: "",
      stderr: "",
    };
  }

  if (options.bootstrapOnly) {
    return {
      mode: "no-changes",
      distSha: priorDistSha,
      releasedCount: 0,
      stdout: `refs/heads/dist already exists at ${priorDistSha}; bootstrap-dist skipped while rebuild=false.\n`,
      stderr: "",
    };
  }

  return planAndPublishReleases(deps, options, remote, priorDistSha, pinState.pinnedShas);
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
    let stat: fs.Stats;
    try {
      stat = fs.lstatSync(current);
    } catch (error) {
      if (error instanceof Error && "code" in error && error.code === "ENOENT") {
        break;
      }
      throw error;
    }
    if (stat.isSymbolicLink()) {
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
