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

function trackingProblem(path) {
  for (let dir = dirname(path); ; dir = dirname(dir)) {
    const gitDir = join(dir, ".git");
    const entry = lstatSync(gitDir, { throwIfNoEntry: false });
    if (entry && (!entry.isDirectory() || readdirSync(gitDir).length)) {
      const result = spawnSync(
        "git",
        [
          "-C",
          dir,
          "--git-dir",
          gitDir,
          "--work-tree",
          dir,
          "--literal-pathspecs",
          "ls-files",
          "--with-tree=HEAD",
          "--",
          relative(dir, path),
        ],
        {
          cwd: pluginRoot,
          env: { ...process.env, GIT_INDEX_FILE: undefined },
          encoding: "utf8",
          windowsHide: true,
        },
      );
      if (result.error || result.status !== 0) return UNVERIFIED;
      if (result.stdout) return "comes from a file tracked by git";
    }
    if (dirname(dir) === dir) return null;
  }
}

function sourceProblem(file, workspace = []) {
  try {
    const stat = lstatSync(file);
    if (!stat.isFile() || stat.nlink !== 1) return "requires a regular settings file without links";
    const path = realpathSync.native(file);
    for (const root of workspace) {
      const rel = relative(realpathSync.native(root), path);
      if (!isAbsolute(rel) && !rel.startsWith(`..${sep}`) && rel !== "..")
        return "requires settings outside the workspace";
    }
    return trackingProblem(path);
  } catch {
    return UNVERIFIED;
  }
}

export function operatorUserConfig({
  install = resolveInstall(pluginRoot),
  managed = managedSettingsFiles,
  product,
  workspace,
} = {}) {
  const option = UNSANDBOXED_OPTIONS.get(product);
  const unsandboxed = { option, enabled: false };
  let userConfig;
  try {
    const files = managed();
    const modes = readOperatorOptions(install, files, MODE_OPTIONS);
    userConfig = Object.fromEntries(Object.entries(modes).map(([key, { value }]) => [key, value]));
    if (USER_OPTIONS.includes(option)) {
      const grant = readOperatorOptions(install, files, [option], { booleans: true })[option];
      if (grant?.value === "true" && workspace?.length) {
        const why = sourceProblem(grant.file, workspace);
        if (why) return { userConfig, unsandboxed, problem: `${option} ${why}; ignored` };
        unsandboxed.enabled = true;
      }
    }
    return { userConfig, unsandboxed, problem: null };
  } catch (error) {
    if (!(error instanceof OptionsError)) throw error;
    const ignored = userConfig ? `${option} ignored` : "the userConfig layer is not read";
    return { userConfig: userConfig ?? {}, unsandboxed, problem: `${error.message}; ${ignored}` };
  }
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
