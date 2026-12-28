import { spawnSync } from "node:child_process";
import { existsSync, lstatSync, readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { basename, dirname, isAbsolute, join, relative, sep } from "node:path";
import { fileURLToPath } from "node:url";

import { resolve } from "../../lib/config-cascade.mjs";
import {
  managedSettingsFiles,
  OptionsError,
  readOperatorOptions,
  resolveInstall,
} from "../../lib/plugin-options.mjs";
import { runGit, withoutRepositoryOverrides } from "./git.mjs";

export const pluginRoot = join(
  dirname(realpathSync.native(fileURLToPath(import.meta.url))),
  "..",
  "..",
);

const readJson = (file) => JSON.parse(readFileSync(join(pluginRoot, file), "utf8"));

const manifest = readJson(".claude-plugin/plugin.json");
export const USER_OPTIONS = Object.keys(manifest.userConfig);

const MODE_OPTIONS = USER_OPTIONS.filter((key) => key.endsWith("_mode"));
const OPERATOR_ONLY = new Map([
  ["antigravity", { binary: "antigravity_binary_path", grant: "antigravity_unsandboxed_enabled" }],
  ["codex", { binary: "codex_binary_path" }],
]);
const UNVERIFIED = "cannot verify that the settings file is untracked";

function trackedFiles(dir, gitDir, path) {
  const git = (...args) => runGit(dir, ["--git-dir", gitDir, "--work-tree", dir, ...args]);
  const file = relative(dir, path);
  const result = git("ls-files", "--with-tree=HEAD", "--", file);
  if (result.error || result.status !== 128) return result;

  const head = git("symbolic-ref", "--quiet", "HEAD");
  if (head.error || head.status !== 0 || !head.stdout.startsWith("refs/heads/")) return result;
  const branch = git("for-each-ref", "--format=%(refname)", head.stdout.trimEnd());
  if (branch.error || branch.status !== 0 || branch.stdout !== "" || branch.stderr !== "")
    return result;
  return git("ls-files", "--", file);
}

function hasGitMetadata(gitDir) {
  const entry = lstatSync(gitDir, { throwIfNoEntry: false });
  return entry && (!entry.isDirectory() || readdirSync(gitDir).length > 0);
}

function trackingProblem(path) {
  for (let dir = dirname(path); ; dir = dirname(dir)) {
    const unverified = `${UNVERIFIED} in ${dir}. Check Git access and repair HEAD or the index before retrying`;
    try {
      const gitDir = join(dir, ".git");
      if (hasGitMetadata(gitDir)) {
        const result = trackedFiles(dir, gitDir, path);
        if (result.error || result.status !== 0) return unverified;
        if (result.stdout) return "the settings file is tracked by git";
      }
    } catch {
      return unverified;
    }
    if (dirname(dir) === dir) return null;
  }
}

function contains(root, path) {
  const rel = relative(root, path);
  return !isAbsolute(rel) && rel !== ".." && !rel.startsWith(`..${sep}`);
}

export function workspaceDirectories(cwd, projectRoot) {
  const dirs = new Set([cwd, projectRoot]);
  let parent = dirname(cwd);
  while (!dirs.has(parent) && contains(projectRoot, parent)) {
    dirs.add(parent);
    parent = dirname(parent);
  }
  return [...dirs];
}

function resolveFutureDirectory(dir) {
  let parent = dir;
  while (parent !== dirname(parent) && !lstatSync(parent, { throwIfNoEntry: false }))
    parent = dirname(parent);
  return join(realpathSync.native(parent), relative(parent, dir));
}

const overlaps = (left, right) => contains(left, right) || contains(right, left);

export function binaryWorkspaceProblem(workspace, executable, addDirs = []) {
  if (!isAbsolute(executable)) return "the CLI executable path is not absolute";
  try {
    const folder = dirname(executable);
    const folders = [folder, realpathSync.native(folder), dirname(realpathSync.native(executable))];
    const holdsExecutable = (root) => folders.some((dir) => contains(root, dir));
    if (workspace.some((dir) => holdsExecutable(realpathSync.native(dir))))
      return "the workspace contains the CLI executable or its link. Choose an installation outside the workspace, or run from another directory";
    const extra = addDirs.find(holdsExecutable);
    return extra
      ? `--add-dir ${JSON.stringify(extra)} contains the CLI executable or its link. Choose a separate directory for writes`
      : null;
  } catch {
    return "cannot verify that the workspace is separate from the CLI executable";
  }
}

export const repoConfigDirs = (workspace, prefix) =>
  workspace.map((dir) => join(dir, prefix)).filter((dir) => existsSync(dir));

function linkedPaths(path, seen = new Set()) {
  const target = realpathSync.native(path);
  if (seen.has(target)) return seen;
  seen.add(target);
  if (statSync(target).isDirectory()) followLinks(target, seen);
  return seen;
}

function followLinks(dir, seen) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === ".git") continue;
    const path = join(dir, entry.name);
    if (entry.isDirectory()) followLinks(path, seen);
    else if (entry.isSymbolicLink() && existsSync(path)) linkedPaths(path, seen);
  }
}

const STATUS_ARGS = [
  "status",
  "--porcelain=v1",
  "-z",
  "--untracked-files=all",
  "--ignored",
  "--ignore-submodules=none",
  "--",
];
const MAX_CAUSE_LENGTH = 200;

function firstLine(text) {
  const lines = text.trim().split(/[\r\n]+/);
  const line = lines.find((entry) => entry.startsWith("fatal:")) ?? lines[0];
  return line.replace(/\p{Cc}/gu, " ").slice(0, MAX_CAUSE_LENGTH);
}

function gitFailure(path, { error, stderr, status }) {
  const cause = error?.message ?? (firstLine(stderr) || `exit ${status}`);
  return new Error(`${cause}, in ${JSON.stringify(path)}`);
}

function topLevelOf(dir) {
  const result = runGit(dir, ["rev-parse", "--show-toplevel"]);
  if (result.error || result.status !== 0) throw gitFailure(dir, result);
  return realpathSync.native(result.stdout.replace(/\r?\n$/, ""));
}

const unverifiedConfig = (prefix, error) =>
  new Error(
    `cannot verify that the configuration in ${prefix} is committed (${firstLine(error.message)}), and the CLI can load hooks and MCP servers from there. Fix the cause, or remove the configuration. It must be committed in a Git repository`,
  );

function pathspecsByRepository(workspace, prefixes) {
  const repositories = new Map();
  const topLevels = new Map();
  const topLevel = (dir) => {
    if (!topLevels.has(dir)) topLevels.set(dir, topLevelOf(dir));
    return topLevels.get(dir);
  };
  const add = (prefix, path, dir, workspaceRoot) => {
    const root = topLevel(dir);
    if (!contains(root, path))
      throw new Error(`${JSON.stringify(path)} is outside its Git work tree`);
    const pathspecs = repositories.get(root) ?? new Map();
    repositories.set(root, pathspecs);
    const pathspec = relative(root, path).split(sep).join("/") || ".";
    if (pathspecs.has(pathspec)) return;
    pathspecs.set(pathspec, prefix);
    const mustBeCommittedInWorkspace = root !== workspaceRoot && contains(workspaceRoot, root);
    if (mustBeCommittedInWorkspace) add(prefix, root, dirname(root), workspaceRoot);
  };
  const seen = new Set();
  const addConfigDir = (prefix, configDir) => {
    const parent = realpathSync.native(dirname(configDir));
    const entry = join(parent, basename(configDir));
    const workspaceRoot = topLevel(parent);
    add(prefix, entry, parent, workspaceRoot);
    for (const path of linkedPaths(entry, seen))
      add(prefix, path, statSync(path).isDirectory() ? path : dirname(path), workspaceRoot);
  };
  for (const prefix of prefixes) {
    try {
      for (const configDir of repoConfigDirs(workspace, prefix)) addConfigDir(prefix, configDir);
    } catch (error) {
      throw unverifiedConfig(prefix, error);
    }
  }
  return repositories;
}

function firstUncommitted(workspace, prefixes) {
  for (const [root, pathspecs] of pathspecsByRepository(workspace, prefixes)) {
    const result = runGit(root, [...STATUS_ARGS, ...pathspecs.keys()]);
    const [entry] = (result.stdout ?? "").split("\0");
    const [[, firstPrefix]] = pathspecs;
    if (entry) {
      const path = entry.slice("XY ".length);
      const covers = ([pathspec]) => pathspec === "." || `${path}/`.startsWith(`${pathspec}/`);
      const [, prefix] = [...pathspecs].find(covers) ?? [null, firstPrefix];
      return { code: entry.slice(0, 2), file: join(root, path), prefix };
    }
    if (result.error || result.status !== 0)
      throw unverifiedConfig(firstPrefix, gitFailure(root, result));
  }
  return null;
}

const UNCOMMITTED_STATES = {
  "??": { state: "untracked", fix: "Commit it, stash it with git stash push -u, or remove it" },
  "!!": { state: "ignored", fix: "Stage it with git add -f and commit it, or remove it" },
};
const MODIFIED = { state: "modified", fix: "Commit, stash or restore it" };

export function repoConfigProblem(workspace, prefixes = []) {
  try {
    const found = firstUncommitted(workspace, prefixes);
    if (!found) return null;
    const { state, fix } = UNCOMMITTED_STATES[found.code] ?? MODIFIED;
    return `the workspace has uncommitted configuration in ${found.prefix} (${state}: ${JSON.stringify(found.file)}), and the CLI can load hooks and MCP servers from there. ${fix}, then run again`;
  } catch (error) {
    return error.message;
  }
}

function writeConflict(workspace, addDirs, userSettings, managedFiles, candidates) {
  try {
    const dirs = new Set(managedFiles.map(dirname));
    if (userSettings) dirs.add(dirname(userSettings));
    if (managedFiles.length) dirs.add(join(dirname(managedFiles[0]), "managed-settings.d"));
    const protectedDirs = [...dirs].map(resolveFutureDirectory);
    const conflicts = (path) => protectedDirs.some((root) => overlaps(path, root));
    const extra = addDirs.find(conflicts);
    if (extra)
      return `--add-dir ${JSON.stringify(extra)} overlaps an operator configuration directory. Choose a separate directory for writes`;
    if (workspace.some((dir) => conflicts(realpathSync.native(dir))))
      return "the workspace overlaps an operator configuration directory. Use --mode read-only or choose a separate workspace";
    for (const candidate of candidates) {
      const dir = dirname(candidate);
      const target = resolveFutureDirectory(dir);
      const conflict = addDirs.find((path) => overlaps(path, dir) || overlaps(path, target));
      if (conflict)
        return `--add-dir ${JSON.stringify(conflict)} overlaps a CLI candidate directory. Choose a separate directory for writes`;
    }
    return null;
  } catch {
    return "cannot verify that writable directories are separate from operator settings and CLI candidates";
  }
}

function sourceProblem(file, conflict) {
  if (conflict) return conflict;
  try {
    const stat = lstatSync(file);
    if (!stat.isFile() || stat.nlink !== 1) return "use a regular settings file without links";
    return trackingProblem(realpathSync.native(file));
  } catch {
    return `${UNVERIFIED} at ${file}. Check file permissions and retry`;
  }
}

function binaryOverride(option, binary, conflict) {
  if (!binary?.value) return {};
  const why =
    sourceProblem(binary.file, conflict) || (!isAbsolute(binary.value) && "use an absolute path");
  return why ? { problem: `${option} ignored (${why})` } : { path: binary.value };
}

function readGrant({ install, files, option, conflict }) {
  const denied = { option, enabled: false, reason: null };
  if (!USER_OPTIONS.includes(option)) return denied;
  const grant = readOperatorOptions(install, files, [option], { booleans: true })[option];
  if (grant?.value !== "true") return denied;
  const reason = sourceProblem(grant.file, conflict);
  return { option, enabled: reason === null, reason };
}

export function operatorUserConfig({
  install = resolveInstall(pluginRoot),
  managed = managedSettingsFiles,
  product,
  use,
  workspace = [],
  addDirs = [],
  candidates = [],
} = {}) {
  const { grant: option, binary: binaryOption } = OPERATOR_ONLY.get(product) ?? {};
  const modeOption = `${product}_uses_${use}_mode`;
  let override;
  let unsandboxed;
  let userConfig;
  let writeProblem;
  let problem;
  try {
    const files = managed();
    writeProblem = writeConflict(workspace, addDirs, install.userSettings, files, candidates);
    const keys = USER_OPTIONS.includes(binaryOption)
      ? [...MODE_OPTIONS, binaryOption]
      : MODE_OPTIONS;
    const { [binaryOption]: binary, ...modes } = readOperatorOptions(install, files, keys);
    userConfig = Object.fromEntries(Object.entries(modes).map(([key, { value }]) => [key, value]));
    const conflict = workspace.length ? writeProblem : "cannot verify the workspace";
    override = binaryOverride(binaryOption, binary, conflict);
    unsandboxed = readGrant({ install, files, option, conflict });
    if (unsandboxed.reason) problem = `${option} ignored (${unsandboxed.reason})`;
    if (
      modes[modeOption] &&
      !manifest.userConfig[modeOption].options.includes(modes[modeOption].value)
    )
      writeProblem ??= `invalid ${modeOption} in operator settings. Choose read-only or write`;
  } catch (error) {
    if (!(error instanceof OptionsError)) throw error;
    writeProblem ??= error.message || "cannot read operator settings";
    unsandboxed = { option, enabled: false, reason: writeProblem };
    const ignored = userConfig ? `${option} ignored` : "the userConfig layer is not read";
    problem = `${error.message}; ${ignored}`;
  }
  return {
    userConfig: userConfig ?? {},
    binaryPath: override?.path,
    unsandboxed,
    problem: [override?.problem, problem].filter(Boolean).join(". ") || null,
    writeProblem,
  };
}

const HELPER_FAIL = 3;
const HELPER_NO_HOME = [1, 4, 5];

export function conventionHome(
  projectRoot,
  helper = join(pluginRoot, "lib", "resolve-convention-home.sh"),
) {
  const done = spawnSync("bash", [helper, "--root", projectRoot], {
    cwd: pluginRoot,
    env: withoutRepositoryOverrides(),
    encoding: "utf8",
    timeout: 15_000,
    windowsHide: true,
  });
  if (done.status === 0 && done.stdout.trim()) return { home: done.stdout.trim(), problem: null };
  const fallback = { home: "docs/conventions", problem: null };
  if (HELPER_NO_HOME.includes(done.status)) return fallback;
  if (done.status === HELPER_FAIL) return { ...fallback, problem: done.stderr.trim() };
  const how =
    done.error?.message ?? `exit ${done.status}: ${done.stderr.trim().split(/\r?\n/).at(-1) ?? ""}`;
  return { ...fallback, problem: `the convention-home helper did not run (${how})` };
}

export const binaryNames = (name, platform = process.platform) =>
  platform === "win32" ? [".exe", ".cmd", ".bat"].map((ext) => `${name}${ext}`) : [name];

export function loadConfig({ projectRoot, home = undefined, userConfig } = {}) {
  const result = resolve({
    plugin: "external-agents",
    projectRoot,
    home,
    schema: readJson("schemas/external-agents.schema.json"),
    defaults: readJson("defaults.json"),
    userConfig,
  });
  const errors = result.layers.flatMap((layer) =>
    layer.errors.map((error, index) => {
      const key = layer.error_keys[index]?.replace(".", "_");
      return key?.endsWith("_binary_path") && USER_OPTIONS.includes(key)
        ? `${error}. Value ignored. Set ${key} in user or managed settings outside the workspace`
        : error;
    }),
  );
  return { values: result.values, provenance: result.provenance, layers: result.layers, errors };
}
