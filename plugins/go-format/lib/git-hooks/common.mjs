// GENERATED from lib/git-hooks/common.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  closeSync,
  constants,
  existsSync,
  fstatSync,
  lstatSync,
  mkdirSync,
  openSync,
  readdirSync,
  readFileSync,
  realpathSync,
  renameSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { homedir } from "node:os";
import path from "node:path";
import process from "node:process";

export const EVENTS = ["pre-commit", "pre-push", "commit-msg"];
export const MANAGERS = ["lefthook", "husky", "plain"];
export const NAME_PART = "[a-z0-9][a-z0-9-]*";
export const NAME_RE = new RegExp(`^${NAME_PART}$`);
export const SCRIPT_RE = /^[A-Za-z0-9._-]+\.sh$/;
export const VERSION_RE = /^\d+(?:\.\d+)*$/;
export const VERSION_LINE_RE = /^# plugin-version: (\d+(?:\.\d+)*)$/;
export const STAMP_RE = /^# (\S+) (\S+) sha256:([0-9a-f]{64})$/;
export const MACHINE_SENTINEL = "# plugin-git-hooks-machine-wrapper v1";
export const MACHINE_STATE_FILE = "state.json";
export const MACHINE_PRIOR_FILE = "prior-hooks-path";
export const SHARED_DIR = ".githooks";
export const ATTRIBUTES_LINE = ".githooks/** text eol=lf";
export const LIB_NAME = "check-lib.sh";
export const REFRESH_BACKUP_DIR = ".refresh-backup";
export const REFRESH_BACKUP_LIB = ".refresh-backup-check-lib.sh";
export const HUSKY_NET_TASKS = ".husky/task-runner.json";
export const CONFIG_HOOK_EVENTS = ["commit-msg"];
export const CONFIG_HOOK_FLOOR = [2, 54];
export const WORKTREE_INCLUDE_FLOOR = [2, 56];
export const INCLUDE_IF_RE =
  /^(?:gitdir|gitdir\/i|onbranch|worktree|worktree\/i|hasconfig:remote\.\*\.url):[^\n\0]+$/;
export const INCLUDE_FILE = "hooks.gitconfig";
export const MASTER_DECLINE_KEY = "checks.git-hooks.declined";

const LEFTHOOK_NAMES = ["yml", "yaml", "toml", "json", "jsonc"].flatMap((ext) => [
  `lefthook.${ext}`,
  `.lefthook.${ext}`,
  `.config/lefthook.${ext}`,
]);

export class UsageError extends Error {}

export const lf = (text) => text.replace(/\r\n/g, "\n");
export const posix = (p) => p.split(path.sep).join("/");
export const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
export const assetName = (asset) => path.posix.basename(asset.replace(/\\/g, "/"));
export const assetPaths = (dir, entry) =>
  (entry.assets ?? []).map((asset) => path.join(dir, assetName(asset)));
export const markerText = (plugin, entry) =>
  entry.unskippable
    ? `${plugin.name}/${entry.script}\n# unskippable\n`
    : `${plugin.name}/${entry.script}\n`;
export const hookName = (plugin, entry) => `${plugin.name}-${entry.name}`;
export const hookCommand = (script) => `sh "${posix(script)}"`;
export const declineKey = (plugin, entry) => `checks.${plugin.name}.${entry.name}.declined`;

export function expandHome(p) {
  if (!p) return "";
  if (p === "~") return homedir();
  if (p.startsWith("~/") || p.startsWith("~\\")) return path.join(homedir(), p.slice(2));
  return p;
}

export function compareVersions(a, b) {
  const pa = a.split(".").map(Number);
  const pb = b.split(".").map(Number);
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    const d = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (d !== 0) return Math.sign(d);
  }
  return 0;
}

export function layout(info, scope, manager) {
  const shared = path.join(info.top, SHARED_DIR);
  if (scope === "shared") return { root: shared, dispatchDir: shared };
  if (manager === "plain" && info.hooksPath === SHARED_DIR) {
    return { root: path.join(shared, "local"), dispatchDir: shared };
  }
  return { root: info.hooksDir, dispatchDir: info.hooksDir };
}

export function scopesFor(info) {
  const scopes = [
    { scope: "shared", manager: "lefthook" },
    { scope: "local", manager: "lefthook" },
  ];
  if (info.hooksPath === SHARED_DIR) scopes.push({ scope: "local", manager: "plain" });
  return scopes;
}

export function declineSources(plugin, entry) {
  const out = plugin.earlierNames.map((from) => ({ from, fromEntry: entry.name }));
  for (const rule of plugin.earlierEntries) {
    if (!rule.to.includes(entry.name)) continue;
    for (const from of [plugin.name, ...plugin.earlierNames])
      out.push({ from, fromEntry: rule.from });
  }
  return out;
}

function priorDecline(info, plugin, entry) {
  const values = declineSources(plugin, entry).map((s) =>
    configBool(info, `checks.${s.from}.${s.fromEntry}.declined`),
  );
  return values.includes("true") ? "true" : values.includes("false") ? "false" : "";
}

export const isDeclined = (info, plugin, entry, prior = true) =>
  (configBool(info, declineKey(plugin, entry)) ||
    (prior ? priorDecline(info, plugin, entry) : "") ||
    configBool(info, MASTER_DECLINE_KEY)) === "true";

export function git(cwd, args) {
  const r = spawnSync("git", args, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "pipe"] });
  return { ok: !r.error && r.status === 0, status: r.status, out: (r.stdout ?? "").trim() };
}

const MAX_READ = 1024 * 1024;
const READ_FLAGS = constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0) | (constants.O_NONBLOCK ?? 0);

export function readText(file) {
  let fd;
  try {
    fd = openSync(file, READ_FLAGS);
    const st = fstatSync(fd);
    return st.isFile() && st.size <= MAX_READ ? readFileSync(fd, "utf8") : null;
  } catch {
    return null;
  } finally {
    if (fd !== undefined) closeSync(fd);
  }
}

export const realOr = (p) => {
  try {
    return realpathSync.native(p);
  } catch {
    return p;
  }
};

export function repoInfo(dir) {
  const paths = ["hooks", "info/exclude", "config", "config.worktree"].flatMap((p) => [
    "--git-path",
    p,
  ]);
  const r = git(dir, ["rev-parse", "--show-toplevel", ...paths]);
  const [root, hooks, exclude, config, worktreeConfig] = r.out.split("\n");
  if (!r.ok || !root || worktreeConfig === undefined) return null;
  const abs = (p) => path.resolve(dir, p);
  return {
    top: root,
    hooksDir: abs(hooks),
    excludeFile: abs(exclude),
    ownConfig: [abs(config), abs(worktreeConfig)].map(realOr),
    hooksPath: git(root, ["config", "--get", "core.hooksPath"]).out,
  };
}

function configHome(env) {
  const xdg = env.XDG_CONFIG_HOME;
  return xdg && path.isAbsolute(xdg) ? xdg : path.join(homedir(), ".config");
}

export const configHookDir = (plugin) =>
  path.join(configHome(process.env), "git", "checks", plugin.name);

export function machineHooksDir(env = process.env) {
  const override = env.PLUGIN_GIT_HOOKS_DIR;
  if (override && path.isAbsolute(override)) return override;
  return path.join(configHome(env), "git", "plugin-hooks");
}

export function gitAtLeast(info, [floorMajor, floorMinor]) {
  const m = /(\d+)\.(\d+)/.exec(git(info.top, ["--version"]).out);
  if (!m) return false;
  const [major, minor] = [Number(m[1]), Number(m[2])];
  return major > floorMajor || (major === floorMajor && minor >= floorMinor);
}

export const hasConfigHooks = (info) => gitAtLeast(info, CONFIG_HOOK_FLOOR);

export function configBool(info, key) {
  const r = git(info.top, ["config", "--type=bool", "--get", key]);
  return r.ok ? r.out : r.status === 1 ? "" : "invalid";
}

export function configEntries(info, re, args = []) {
  const tokens = git(info.top, [
    "config",
    ...args,
    "--show-origin",
    "--show-scope",
    "--null",
    "--get-regexp",
    re,
  ]).out.split("\0");
  const out = [];
  for (let i = 0; i + 2 < tokens.length; i += 3) {
    const [key, ...value] = tokens[i + 2].split("\n");
    const origin = tokens[i + 1];
    const file = origin.startsWith("file:")
      ? path.resolve(info.top, origin.slice("file:".length))
      : null;
    out.push({
      scope: tokens[i],
      origin,
      file,
      key,
      value: value.length ? value.join("\n") : null,
    });
  }
  return out;
}

export function fileLines(info, file, re) {
  const all = git(info.top, [
    "config",
    "--file",
    file,
    "--no-includes",
    "--type=bool",
    "--null",
    "--get-regexp",
    re,
  ]);
  if (all.ok || all.status === 1) {
    return all.out
      .split("\0")
      .filter(Boolean)
      .map((t) => {
        const [key, value] = t.split("\n");
        return { file, key, value: value === "true" };
      });
  }
  const lines = configEntries(info, re, ["--file", file, "--no-includes"]);
  const bools = new Map();
  for (const key of new Set(lines.map((l) => l.key))) {
    const r = git(info.top, [
      "config",
      "--file",
      file,
      "--no-includes",
      "--type=bool",
      "--null",
      "--get-all",
      key,
    ]);
    bools.set(key, r.ok ? r.out.split("\0").map((v) => v === "true") : []);
  }
  const seen = new Map();
  return lines.map((l) => {
    const i = seen.get(l.key) ?? 0;
    seen.set(l.key, i + 1);
    return { file, key: l.key, value: bools.get(l.key)[i] ?? null };
  });
}

export const configPath = (info, file) => {
  const rel = posix(path.relative(info.top, file));
  return rel.startsWith("..") ? posix(file) : rel;
};

export const runLine = (info, file) => {
  const p = configPath(info, file);
  return p === posix(file) ? `sh "${p}"` : `sh ${p}`;
};

export const lefthookConfig = (info) =>
  LEFTHOOK_NAMES.find((n) => existsSync(path.join(info.top, n)));

export function lefthookFile(info, scope) {
  const main = lefthookConfig(info) ?? "lefthook.yml";
  if (scope === "shared") return main;
  const dir = path.posix.dirname(main);
  const base = path.posix.basename(main).replace(/^(\.?)lefthook\./, "$1lefthook-local.");
  return dir === "." ? base : `${dir}/${base}`;
}

export const lefthookHook = (info, event) =>
  Boolean(readText(path.join(info.hooksDir, event))?.includes("lefthook"));

export function dirNames(dir) {
  try {
    return readdirSync(dir).map((name) => {
      try {
        return { name, isDir: statSync(path.join(dir, name)).isDirectory() };
      } catch {
        return { name, isDir: false };
      }
    });
  } catch {
    return [];
  }
}

export function symlinkOnPath(anchor, file) {
  const rel = path.relative(anchor, file);
  if (!rel || rel.startsWith("..") || path.isAbsolute(rel)) return file;
  let at = anchor;
  for (const part of rel.split(path.sep)) {
    at = path.join(at, part);
    try {
      if (lstatSync(at).isSymbolicLink()) return at;
    } catch {
      return null;
    }
  }
  return null;
}

export function firstSymlink(anchor, files) {
  for (const file of files) {
    const link = symlinkOnPath(anchor, file);
    if (link) return link;
  }
  return null;
}

export function isNonSymlinkDir(file) {
  try {
    const st = lstatSync(file);
    return st.isDirectory() && !st.isSymbolicLink();
  } catch {
    return false;
  }
}

export function generatedFileState(file, { current, prior, sentinel }) {
  const text = readText(file);
  if (text !== null) {
    if (lf(text) === current) return "ours";
    if (prior.includes(lf(text))) return "prior";
    if (text.includes(sentinel)) return "modified";
  }
  try {
    lstatSync(file);
    return "foreign";
  } catch {
    return "absent";
  }
}

export const copyMode = (text) => (text.startsWith("#!") ? 0o755 : 0o644);

export function execBitMatches(file, mode) {
  if (process.platform === "win32") return true;
  try {
    const st = lstatSync(file);
    return st.isFile() && Boolean(st.mode & 0o100) === Boolean(mode & 0o100);
  } catch {
    return false;
  }
}

export function writeIfChanged(file, text, mode) {
  if (readText(file) === text && (!mode || execBitMatches(file, mode))) return false;
  mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.${process.pid}.tmp`;
  try {
    writeFileSync(tmp, text, { flag: "wx" });
    if (mode) chmodSync(tmp, mode);
    renameSync(tmp, file);
  } finally {
    rmSync(tmp, { force: true });
  }
  return true;
}

export function whichTool(tool) {
  const exts = process.platform === "win32" ? ["", ".exe", ".cmd", ".bat"] : [""];
  for (const dir of (process.env.PATH ?? "").split(path.delimiter)) {
    if (dir && exts.some((ext) => existsSync(path.join(dir, tool + ext)))) return true;
  }
  return false;
}

export function installHint(root, tool) {
  try {
    const req =
      JSON.parse(readFileSync(path.join(root, "prerequisites.json"), "utf8")).requires ?? [];
    const found = req.find((r) => r.id === tool);
    return found ? Object.values(found.install).join("; ") : null;
  } catch {
    return null;
  }
}

const RESOLVE_TIMEOUT_MS = 20_000;
export function resolvedTools(info, plugin, entry) {
  const fallback = () => entry.tools.map((tool) => ({ tool, found: whichTool(tool) }));
  if (!entry.resolved) return fallback();
  const r = spawnSync("sh", [path.join(plugin.root, "git-hooks", entry.script), "--resolve"], {
    cwd: info.top,
    encoding: "utf8",
    timeout: RESOLVE_TIMEOUT_MS,
    stdio: ["ignore", "pipe", "ignore"],
  });
  if (r.error || r.status !== 0) return fallback();
  return r.stdout
    .split(/\r?\n/)
    .map((line) => line.split("\t"))
    .filter((c) => /^adapter:/.test(c[2] ?? "") && c[3])
    .map((c) => ({ tool: c[3], found: c[4] === "yes" }));
}

export const missingTools = (info, plugin, entry) =>
  resolvedTools(info, plugin, entry)
    .filter((t) => !t.found)
    .map((t) => t.tool);
