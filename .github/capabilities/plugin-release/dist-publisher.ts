export const DEFAULT_DIST_AUTHOR_NAME = "melodic-release[bot]";
export const DEFAULT_DIST_AUTHOR_EMAIL = "337859524+melodic-release[bot]@users.noreply.github.com"; // magic-id: allow melodic-release[bot] GitHub App noreply address (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

const SHA_40_HEX_RE = /^[0-9a-f]{40}$/u;
const DATE_RE = /^\d{4}-\d{2}-\d{2}$/u;
const SEMVER_RE = /^\d+\.\d+\.\d+$/u;
const PLUGIN_NAME_RE = /^[a-z0-9][a-z0-9-]*$/u;
const SAFE_REMOTE_RE = /^[A-Za-z0-9][A-Za-z0-9._-]*$/u;
const DIST_REFSPEC_RE = /^[0-9a-f]{40}:refs\/heads\/dist$/u;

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
  readonly pushArgs: readonly [string, string, string];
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
  readonly preStampedPlugins?: readonly string[] | undefined;
  readonly date: string;
  readonly remote?: string;
  readonly branch?: string;
  readonly authorName?: string;
  readonly authorEmail?: string;
  readonly commitMessage?: string;
  readonly allowBootstrap?: boolean;
  readonly allowBootstrapRefresh?: boolean;
}

export interface PublishDistResult {
  readonly distSha: string;
  readonly priorDistSha: string | null;
  readonly stampedPlugins: readonly string[];
  readonly pushArgs: readonly [string, string, string];
}

interface PendingStampWrite {
  readonly plugin: string;
  readonly manifestPath: string;
  readonly updatedManifest: string;
  readonly changelogPath: string;
  readonly updatedChangelog: string;
}

export const buildAppendOnlyPushArgs = (
  remote: string,
  commitSha: string,
): readonly [string, string, string] => {
  if (!SAFE_REMOTE_RE.test(remote)) {
    throw new Error(`Invalid git remote name for append-only dist push: "${remote}"`);
  }
  if (!SHA_40_HEX_RE.test(commitSha)) {
    throw new Error(`Invalid 40-hex commit SHA for append-only dist push: "${commitSha}"`);
  }
  const args: readonly [string, string, string] = Object.freeze([
    "push",
    remote,
    `${commitSha}:refs/heads/dist`,
  ]);
  validateNonForcePushArgs(args);
  return args;
};

export const validateNonForcePushArgs = (args: readonly string[]): void => {
  if (args.length !== 3 || args[0] !== "push") {
    throw new Error(
      `Refusing non-allowlisted git push arguments: expected ["push", <remote>, "<40-hex>:refs/heads/dist"]`,
    );
  }
  const remote = args[1] ?? "";
  const refspec = args[2] ?? "";
  if (!SAFE_REMOTE_RE.test(remote)) {
    throw new Error(`Refusing unsafe git push remote argument: "${remote}"`);
  }
  if (!DIST_REFSPEC_RE.test(refspec)) {
    throw new Error(
      `Refusing non-append-only git push refspec "${refspec}": must match "<40-hex>:refs/heads/dist"`,
    );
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
  if (matches?.length !== 1) {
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
  if (headingMatch) {
    const before = normalized.slice(0, headingMatch.index);
    const after = normalized.slice(headingMatch.index);
    return `${before}${entry}\n${after}`;
  }
  const separator = normalized.endsWith("\n") ? "\n" : "\n\n";
  return `${normalized}${separator}${entry}`;
};

const prepareStampedPlugin = (
  port: GitPublishPort,
  distDir: string,
  spec: DistStampSpec,
  date: string,
): PendingStampWrite => {
  if (!PLUGIN_NAME_RE.test(spec.plugin)) {
    throw new Error(`Invalid plugin name "${spec.plugin}" in dist release spec`);
  }
  const manifestPath = `${distDir}/plugins/${spec.plugin}/.claude-plugin/plugin.json`;
  const changelogPath = `${distDir}/plugins/${spec.plugin}/CHANGELOG.md`;

  if (!port.fileExists(manifestPath)) {
    throw new Error(`Missing assembled manifest: ${manifestPath}`);
  }
  if (!port.fileExists(changelogPath)) {
    throw new Error(`Missing assembled changelog: ${changelogPath}`);
  }

  return {
    plugin: spec.plugin,
    manifestPath,
    updatedManifest: stampPluginVersion(
      port.readTextFile(manifestPath),
      spec.oldVersion,
      spec.newVersion,
    ),
    changelogPath,
    updatedChangelog: prependChangelogEntry(
      port.readTextFile(changelogPath),
      spec.newVersion,
      date,
      spec.changelogBody,
    ),
  };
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

const validatePublishOptions = (
  options: PublishDistOptions,
): { readonly distDir: string; readonly remote: string; readonly branch: string } => {
  const distDir = options.distDir.replace(/\/+$/u, "");
  if (distDir.length === 0) {
    throw new Error("distDir must not be empty");
  }
  const preStamped = options.preStampedPlugins ?? [];
  for (const name of preStamped) {
    if (!PLUGIN_NAME_RE.test(name)) {
      throw new Error(`Invalid plugin name "${name}" in preStampedPlugins`);
    }
  }
  if (
    options.releases.length === 0 &&
    preStamped.length === 0 &&
    !options.allowBootstrap &&
    !options.allowBootstrapRefresh
  ) {
    throw new Error("publishDistRelease requires at least one plugin release");
  }
  if (!DATE_RE.test(options.date)) {
    throw new Error(`Invalid release date "${options.date}": expected YYYY-MM-DD`);
  }
  const remote = options.remote ?? "origin";
  if (!SAFE_REMOTE_RE.test(remote)) {
    throw new Error(`Invalid git remote name "${remote}"`);
  }
  const branch = options.branch ?? "dist";
  if (branch !== "dist") {
    throw new Error(`Refusing to publish assembled plugins to non-dist branch "${branch}"`);
  }
  return { distDir, remote, branch };
};

export const publishDistRelease = (
  port: GitPublishPort,
  options: PublishDistOptions,
): PublishDistResult => {
  const { distDir, remote, branch } = validatePublishOptions(options);
  const preStamped = options.preStampedPlugins ?? [];
  const priorDistSha = resolvePriorDistSha(port, remote, branch, options.allowBootstrap ?? false);
  if (
    options.releases.length === 0 &&
    preStamped.length === 0 &&
    priorDistSha !== null &&
    !options.allowBootstrapRefresh
  ) {
    throw new Error(
      `Refusing empty dist publish: ${remote}/${branch} already exists at ${priorDistSha}`,
    );
  }
  const pendingWrites = options.releases.map((spec) =>
    prepareStampedPlugin(port, distDir, spec, options.date),
  );

  for (const write of pendingWrites) {
    port.writeTextFile(write.manifestPath, write.updatedManifest);
    port.writeTextFile(write.changelogPath, write.updatedChangelog);
  }

  const stampedPlugins = [...new Set([...preStamped, ...pendingWrites.map((w) => w.plugin)])];
  const defaultMessage =
    stampedPlugins.length === 0
      ? `chore(dist): bootstrap assembled plugins (${options.date})`
      : `chore(dist): assemble ${stampedPlugins.length} plugin(s) (${options.date})`;
  const message = options.commitMessage ?? defaultMessage;

  const distSha = port.commitDistTree({
    sourceDir: distDir,
    branch,
    parentSha: priorDistSha,
    message,
    authorName: options.authorName ?? DEFAULT_DIST_AUTHOR_NAME,
    authorEmail: options.authorEmail ?? DEFAULT_DIST_AUTHOR_EMAIL,
  });

  const pushArgs = buildAppendOnlyPushArgs(remote, distSha);
  if (priorDistSha !== null && distSha === priorDistSha) {
    throw new Error(`Refusing no-op dist publish: commit SHA remained ${distSha}`);
  }

  port.pushFastForward({
    remote,
    branch,
    commitSha: distSha,
    expectedRemoteSha: priorDistSha,
    pushArgs,
  });

  return Object.freeze({
    distSha,
    priorDistSha,
    stampedPlugins: Object.freeze(stampedPlugins),
    pushArgs,
  });
};
