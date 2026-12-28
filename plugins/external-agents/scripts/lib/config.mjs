import { spawnSync } from "node:child_process";
import { lstatSync, readdirSync, readFileSync, realpathSync } from "node:fs";
import { dirname, isAbsolute, join, posix, relative, sep, win32 } from "node:path";
import { fileURLToPath } from "node:url";

import { resolve } from "../../lib/config-cascade.mjs";
import {
  managedSettingsFiles,
  OptionsError,
  readOperatorOptions,
  resolveInstall,
} from "../../lib/plugin-options.mjs";

export const pluginRoot = join(
  dirname(realpathSync.native(fileURLToPath(import.meta.url))),
  "..",
  "..",
);

const readJson = (file) => JSON.parse(readFileSync(join(pluginRoot, file), "utf8"));

export const USER_OPTIONS = Object.keys(readJson(".claude-plugin/plugin.json").userConfig);

const MODE_OPTIONS = USER_OPTIONS.filter((key) => key.endsWith("_mode"));
const UNSANDBOXED_OPTIONS = new Map([["antigravity", "antigravity_unsandboxed_enabled"]]);
const UNVERIFIED = "cannot verify that the settings file is untracked";

function trackedFiles(dir, gitDir, path) {
  const git = (...args) =>
    spawnSync(
      "git",
      ["-C", dir, "--git-dir", gitDir, "--work-tree", dir, "--literal-pathspecs", ...args],
      {
        cwd: pluginRoot,
        env: { ...process.env, GIT_INDEX_FILE: undefined },
        encoding: "utf8",
        windowsHide: true,
      },
    );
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
        if (result.stdout) return "comes from a file tracked by git";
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

function resolveFutureDirectory(dir) {
  let parent = dir;
  while (parent !== dirname(parent) && !lstatSync(parent, { throwIfNoEntry: false }))
    parent = dirname(parent);
  return join(realpathSync.native(parent), relative(parent, dir));
}

function writeConflict(workspace, addDirs, userSettings, managedFiles) {
  try {
    const dirs = new Set(managedFiles.map(dirname));
    if (userSettings) dirs.add(dirname(userSettings));
    if (managedFiles.length) dirs.add(join(dirname(managedFiles[0]), "managed-settings.d"));
    const protectedDirs = [...dirs].map(resolveFutureDirectory);
    const overlaps = (path) =>
      protectedDirs.some((root) => contains(path, root) || contains(root, path));
    const extra = addDirs.find(overlaps);
    if (extra)
      return `--add-dir ${JSON.stringify(extra)} overlaps an operator configuration directory. Choose a separate directory for writes`;
    if (workspace.some((dir) => overlaps(realpathSync.native(dir))))
      return "the workspace overlaps an operator configuration directory. Use --mode read-only or choose a separate workspace";
    return null;
  } catch {
    return "cannot verify that writable directories are separate from operator settings";
  }
}

function sourceProblem(file) {
  try {
    const stat = lstatSync(file);
    if (!stat.isFile() || stat.nlink !== 1) return "requires a regular settings file without links";
    return trackingProblem(realpathSync.native(file));
  } catch {
    return `${UNVERIFIED} at ${file}. Check file permissions and retry`;
  }
}

export function operatorUserConfig({
  install = resolveInstall(pluginRoot),
  managed = managedSettingsFiles,
  product,
  workspace = [],
  addDirs = [],
} = {}) {
  const option = UNSANDBOXED_OPTIONS.get(product);
  const unsandboxed = { option, enabled: false };
  let userConfig;
  let problem = null;
  let writeProblem = "cannot locate managed settings to check writable directories";
  try {
    const files = managed();
    writeProblem = writeConflict(workspace, addDirs, install.userSettings, files);
    const modes = readOperatorOptions(install, files, MODE_OPTIONS);
    userConfig = Object.fromEntries(Object.entries(modes).map(([key, { value }]) => [key, value]));
    if (USER_OPTIONS.includes(option)) {
      const grant = readOperatorOptions(install, files, [option], { booleans: true })[option];
      if (grant?.value === "true" && workspace.length) {
        const why = writeProblem || sourceProblem(grant.file);
        if (why) problem = `${option} ${why}; ignored`;
        else unsandboxed.enabled = true;
      }
    }
  } catch (error) {
    if (!(error instanceof OptionsError)) throw error;
    const ignored = userConfig ? `${option} ignored` : "the userConfig layer is not read";
    problem = `${error.message}; ${ignored}`;
  }
  return { userConfig: userConfig ?? {}, unsandboxed, problem, writeProblem };
}

const HELPER_FAIL = 3;
const HELPER_NO_HOME = [1, 4, 5];

export function conventionHome(
  projectRoot,
  helper = join(pluginRoot, "lib", "resolve-convention-home.sh"),
) {
  const done = spawnSync("bash", [helper, "--root", projectRoot], {
    cwd: pluginRoot,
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
  const errors = result.layers.flatMap((layer) => layer.errors ?? []);
  const personalFile = result.layers.find((layer) => layer.name === "local").path;
  for (const [product, settings] of Object.entries(result.values)) {
    const path = settings?.binary_path;
    if (path === undefined) continue;
    const key = `${product}.binary_path`;
    const why =
      result.provenance[key] === "local"
        ? sourceProblem(personalFile) ||
          (!(posix.isAbsolute(path) || win32.isAbsolute(path)) && "must be an absolute path")
        : "is set only in the personal layer, never a committed team file, since it picks the executable that runs";
    if (!why) continue;
    errors.push(`${result.provenance[key]}: ${key} ${why}; ignored`);
    delete settings.binary_path;
    delete result.provenance[key];
  }
  return { values: result.values, provenance: result.provenance, layers: result.layers, errors };
}
