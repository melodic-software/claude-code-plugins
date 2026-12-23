const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/u;
const SEMVER_RE = /^\d+\.\d+\.\d+$/u;

const FORBIDDEN_PUSH_FLAGS = new Set([
  "--force",
  "-f",
  "--force-with-lease",
  "--force-if-includes",
]);

export interface CommitDistTreeOptions {
  readonly sourceDir: string;
  readonly branch: string;
  readonly parentSha: string | null;
  readonly message: string;
  readonly authorName: string;
  readonly authorEmail: string;
}

export interface PushFastForwardOptions {
  readonly remote: string;
  readonly branch: string;
  readonly commitSha: string;
  readonly expectedRemoteSha: string | null;
}

export interface GitPublishPort {
  readTextFile(relPath: string): string;
  writeTextFile(relPath: string, content: string): void;
  fileExists(relPath: string): boolean;
  getRemoteRefSha(remote: string, branch: string): string | null;
  commitDistTree(options: CommitDistTreeOptions): string;
  pushFastForward(options: PushFastForwardOptions): void;
}

export interface DistStampSpec {
  readonly plugin: string;
  readonly oldVersion: string;
  readonly newVersion: string;
  readonly changelogBody: string;
}

export interface PublishDistOptions {
  readonly distDir: string;
  readonly releases: readonly DistStampSpec[];
  readonly date: string;
  readonly remote?: string;
  readonly branch?: string;
  readonly authorName?: string;
  readonly authorEmail?: string;
  readonly commitMessage?: string;
  readonly allowBootstrap?: boolean;
}

export interface PublishDistResult {
  readonly distSha: string;
  readonly priorDistSha: string | null;
  readonly stampedPlugins: readonly string[];
}

export const validateNonForcePushArgs = (args: readonly string[]): void => {
  for (const arg of args) {
    if (
      FORBIDDEN_PUSH_FLAGS.has(arg) ||
      arg.startsWith("--force=") ||
      arg.startsWith("--force-with-lease=")
    ) {
      throw new Error(`Refusing non-append-only git push flag: ${arg}`);
    }
    if (arg.startsWith("+") && arg.includes(":")) {
      throw new Error(`Refusing force refspec on append-only dist branch: ${arg}`);
    }
  }
};

export const stampPluginVersion = (
  manifestText: string,
  oldVersion: string,
  newVersion: string,
): string => {
  if (!SEMVER_RE.test(oldVersion) || !SEMVER_RE.test(newVersion)) {
    throw new Error(`Versions must match MAJOR.MINOR.PATCH: "${oldVersion}" -> "${newVersion}"`);
  }
  const escapedOld = oldVersion.replace(/\./gu, "\\.");
  const lineRe = new RegExp(`^([ \\t]*"version"[ \\t]*:[ \\t]*")${escapedOld}(".*)$`, "gmu");
  const matches = manifestText.match(lineRe);
  if (!matches || matches.length !== 1) {
    throw new Error(
      `Expected exactly one "version": "${oldVersion}" line in plugin.json, found ${matches?.length ?? 0}`,
    );
  }
  const updated = manifestText.replace(lineRe, `$1${newVersion}$2`);
  const parsed: unknown = JSON.parse(updated);
  if (
    parsed === null ||
    typeof parsed !== "object" ||
    (parsed as { version?: unknown }).version !== newVersion
  ) {
    throw new Error(`Stamping version ${newVersion} did not produce valid plugin.json`);
  }
  return updated;
};

export const prependChangelogEntry = (
  changelogText: string,
  newVersion: string,
  date: string,
  bodyMarkdown: string,
): string => {
  if (!SEMVER_RE.test(newVersion)) {
    throw new Error(`Invalid changelog version "${newVersion}"`);
  }
  if (!DATE_RE.test(date)) {
    throw new Error(`Invalid changelog date "${date}": expected YYYY-MM-DD`);
  }
  if (changelogText.includes(`## [${newVersion}]`)) {
    throw new Error(`CHANGELOG.md already contains a "## [${newVersion}]" section`);
  }
  const trimmedBody = bodyMarkdown.trim();
  const entry =
    trimmedBody.length > 0
      ? `## [${newVersion}] - ${date}\n\n${trimmedBody}\n`
      : `## [${newVersion}] - ${date}\n`;

  const normalized = changelogText.replace(/\r\n/gu, "\n");
  const headingMatch = /^##[ \t]+\[?\d+\.\d+/mu.exec(normalized);
  if (headingMatch && headingMatch.index !== undefined) {
    const before = normalized.slice(0, headingMatch.index);
    const after = normalized.slice(headingMatch.index);
    return `${before}${entry}\n${after}`;
  }
  const separator = normalized.endsWith("\n") ? "\n" : "\n\n";
  return `${normalized}${separator}${entry}`;
};

const stampAssembledPlugin = (
  port: GitPublishPort,
  distDir: string,
  spec: DistStampSpec,
  date: string,
): void => {
  const manifestPath = `${distDir}/plugins/${spec.plugin}/.claude-plugin/plugin.json`;
  const changelogPath = `${distDir}/plugins/${spec.plugin}/CHANGELOG.md`;

  if (!port.fileExists(manifestPath)) {
    throw new Error(`Missing assembled manifest: ${manifestPath}`);
  }
  if (!port.fileExists(changelogPath)) {
    throw new Error(`Missing assembled changelog: ${changelogPath}`);
  }

  const updatedManifest = stampPluginVersion(
    port.readTextFile(manifestPath),
    spec.oldVersion,
    spec.newVersion,
  );
  const updatedChangelog = prependChangelogEntry(
    port.readTextFile(changelogPath),
    spec.newVersion,
    date,
    spec.changelogBody,
  );

  port.writeTextFile(manifestPath, updatedManifest);
  port.writeTextFile(changelogPath, updatedChangelog);
};

const resolvePriorDistSha = (
  port: GitPublishPort,
  remote: string,
  branch: string,
  allowBootstrap: boolean,
): string | null => {
  const priorDistSha = port.getRemoteRefSha(remote, branch);
  if (priorDistSha === null) {
    if (!allowBootstrap) {
      throw new Error(
        `Remote ref "${remote}/${branch}" does not exist; pass allowBootstrap to create the initial dist commit`,
      );
    }
    return null;
  }
  if (!SHA_40_HEX_RE.test(priorDistSha)) {
    throw new Error(`Invalid prior dist SHA returned for ${remote}/${branch}: "${priorDistSha}"`);
  }
  return priorDistSha;
};

export const publishDistRelease = (
  port: GitPublishPort,
  options: PublishDistOptions,
): PublishDistResult => {
  const distDir = options.distDir.replace(/\/+$/u, "");
  if (distDir.length === 0) {
    throw new Error("distDir must not be empty");
  }
  if (options.releases.length === 0) {
    throw new Error("publishDistRelease requires at least one plugin release");
  }
  if (!DATE_RE.test(options.date)) {
    throw new Error(`Invalid release date "${options.date}": expected YYYY-MM-DD`);
  }

  const remote = options.remote ?? "origin";
  const branch = options.branch ?? "dist";
  if (branch !== "dist") {
    throw new Error(`Refusing to publish assembled plugins to non-dist branch "${branch}"`);
  }

  const stampedPlugins = options.releases.map((spec) => {
    stampAssembledPlugin(port, distDir, spec, options.date);
    return spec.plugin;
  });

  const priorDistSha = resolvePriorDistSha(port, remote, branch, options.allowBootstrap ?? false);
  const message =
    options.commitMessage ??
    `chore(dist): assemble ${stampedPlugins.length} plugin(s) (${options.date})`;

  const distSha = port.commitDistTree({
    sourceDir: distDir,
    branch,
    parentSha: priorDistSha,
    message,
    authorName: options.authorName ?? "melodic-plugin-release[bot]",
    authorEmail: options.authorEmail ?? "melodic-plugin-release[bot]@users.noreply.github.com",
  });

  if (!SHA_40_HEX_RE.test(distSha)) {
    throw new Error(`commitDistTree returned invalid 40-hex commit SHA: "${distSha}"`);
  }
  if (priorDistSha !== null && distSha === priorDistSha) {
    throw new Error(`Refusing no-op dist publish: commit SHA remained ${distSha}`);
  }

  port.pushFastForward({
    remote,
    branch,
    commitSha: distSha,
    expectedRemoteSha: priorDistSha,
  });

  return Object.freeze({
    distSha,
    priorDistSha,
    stampedPlugins: Object.freeze(stampedPlugins),
  });
};
