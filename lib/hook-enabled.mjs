import { execFileSync } from "node:child_process";
import {
  accessSync,
  closeSync,
  constants,
  fstatSync,
  lstatSync,
  openSync,
  readdirSync,
  readFileSync,
  realpathSync,
  statSync,
} from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const MANAGED_DIRS = {
  darwin: "/Library/Application Support/ClaudeCode",
  linux: "/etc/claude-code",
  win32: "C:/Program Files/ClaudeCode",
};

const PLUGIN_RE = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;
const KEY_RE = /^[a-z][a-z0-9_]*_enabled$/;
const CONVENTION_HOME_BEGIN = "<!-- BEGIN GENERATED: convention-home -->";
const CONVENTION_HOME_END = "<!-- END GENERATED: convention-home -->";
const CONVENTION_HOME_MAX_LINE = 4096;
const CONVENTION_HOME_SEG_RE = /^[A-Za-z0-9._-]+$/;

const isObject = (value) => value !== null && typeof value === "object" && !Array.isArray(value);

function toPosix(raw) {
  let p = String(raw ?? "").replaceAll("\\", "/");
  const m = /^([A-Za-z]):(\/.*)?$/.exec(p);
  if (m) p = `/${m[1].toLowerCase()}${m[2] ?? ""}`;
  if (/^\/+$/.test(p)) return "/";
  return p.replace(/\/+$/, "");
}

export function isNoRepositoryLayer(root, homeDir) {
  const normRoot = toPosix(root);
  const normHome = toPosix(homeDir);
  if (!normRoot) return true;
  if (!normHome) return false;
  if (normRoot === "/") return normHome.startsWith("/");
  return normRoot === normHome || `${normHome}/`.startsWith(`${normRoot}/`);
}

function reportDropped(key, value, source, writeErr) {
  const shown = value.length <= 60 ? value : `${value.slice(0, 60)}...`;
  writeErr(
    `hook-enabled: ${key}: dropped "${shown}" from ${source}; only an unquoted true or false is read`,
  );
}

export function resolveInstall(sourceFile) {
  const norm = String(sourceFile ?? "").replaceAll("\\", "/");
  if (!norm.startsWith("/") && !/^[A-Za-z]:\//.test(norm)) return null;
  const marker = "/plugins/cache/";
  const idx = norm.lastIndexOf(marker);
  if (idx < 0) return null;
  const rest = norm.slice(idx + marker.length).split("/");
  if (rest.length < 3 || !rest[0] || !rest[1] || !rest[2]) return null;
  const [marketplace, name] = rest;
  return { id: `${name}@${marketplace}`, settingsFile: `${norm.slice(0, idx)}/settings.json` };
}

function userSettingsFile(env) {
  const dir = env.CLAUDE_CONFIG_DIR || (env.HOME ? `${env.HOME}/.claude` : "");
  if (!dir) return null;
  return `${dir.replaceAll("\\", "/").replace(/\/+$/, "")}/settings.json`;
}

function defaultManagedFiles(platform) {
  const dir = MANAGED_DIRS[platform];
  if (!dir) return [];
  const files = [];
  const primary = `${dir}/managed-settings.json`;
  try {
    if (statSync(primary).isFile()) files.push(primary);
  } catch {}
  const dropinDir = `${dir}/managed-settings.d`;
  let names = [];
  try {
    names = readdirSync(dropinDir);
  } catch {}
  for (const name of names.filter((n) => n.endsWith(".json") && !n.startsWith(".")).sort()) {
    const full = `${dropinDir}/${name}`;
    try {
      if (statSync(full).isFile()) files.push(full);
    } catch {}
  }
  return files;
}

function stringifyOptionValue(raw) {
  if (typeof raw === "boolean") return String(raw);
  if (typeof raw === "string") return raw;
  return JSON.stringify(raw);
}

function extractOption(text, { key, id, name, from, writeErr }) {
  let settings;
  try {
    settings = JSON.parse(text);
  } catch {
    return null;
  }
  if (!isObject(settings) || !isObject(settings.pluginConfigs)) return null;
  const values = new Set();
  for (const [entryKey, entry] of Object.entries(settings.pluginConfigs)) {
    const match = id ? entryKey === id : entryKey.startsWith(`${name}@`);
    if (
      !match ||
      !isObject(entry) ||
      !isObject(entry.options) ||
      !Object.hasOwn(entry.options, key)
    )
      continue;
    const raw = entry.options[key];
    if (raw !== null && raw !== undefined) values.add(stringifyOptionValue(raw));
  }
  if (values.size === 0) return null;
  if (values.size > 1) {
    writeErr(
      `hook-enabled: ${key}: skipped ${from}; entries for more than one marketplace set different values`,
    );
    return null;
  }
  return [...values][0];
}

function isTrustedManagedFile(file, fstat) {
  const pstat = lstatSync(file);
  const sameFile = fstat.dev === pstat.dev && fstat.ino === pstat.ino;
  const rootOwned = fstat.uid === 0;
  const noGroupOrOtherWrite = (fstat.mode & 0o022) === 0;
  let writableBySelf = false;
  const isRoot = typeof process.geteuid === "function" && process.geteuid() === 0;
  if (!isRoot) {
    try {
      accessSync(file, constants.W_OK);
      writableBySelf = true;
    } catch {
      writableBySelf = false;
    }
  }
  return sameFile && rootOwned && noGroupOrOtherWrite && !writableBySelf;
}

function readManagedFile(file, ownerCheck, lookup) {
  let fd;
  try {
    fd = openSync(file, constants.O_RDONLY | (constants.O_NONBLOCK ?? 0));
    const fstat = fstatSync(fd);
    if (!fstat.isFile()) return null;
    const trusted = ownerCheck ? isTrustedManagedFile(file, fstat) : true;
    const text = readFileSync(fd, "utf8");
    const value = extractOption(text, lookup);
    if (value === null) return null;
    return { value, trusted };
  } catch {
    return null;
  } finally {
    if (fd !== undefined) {
      try {
        closeSync(fd);
      } catch {}
    }
  }
}

function applyManagedHit(hit, { key, file, from, writeErr }, current) {
  if (hit.value === "true") return "true";
  if (hit.value === "false") {
    if (!hit.trusted) {
      writeErr(
        `hook-enabled: ${key}: skipped false from ${file}; a managed file that turns a guard off must be root-owned and writable by no one else`,
      );
      return current;
    }
    return "false";
  }
  reportDropped(key, hit.value, from, writeErr);
  return current;
}

function resolveManagedValue(
  { key, name, sourceFile, platform, writeErr },
  managedFilesOpt,
  ownerCheckOpt,
) {
  let id = "";
  let entryLabel;
  if (name) {
    entryLabel = `${name}@*`;
  } else {
    const install = resolveInstall(sourceFile);
    if (!install) return null;
    id = install.id;
    entryLabel = id;
  }
  const files = managedFilesOpt ?? defaultManagedFiles(platform);
  const ownerCheck = ownerCheckOpt ?? platform === "linux";
  let resolved = null;
  for (const file of files) {
    const from = `pluginConfigs["${entryLabel}"] in ${file}`;
    const hit = readManagedFile(file, ownerCheck, { key, id, name, from, writeErr });
    if (hit) resolved = applyManagedHit(hit, { key, file, from, writeErr }, resolved);
  }
  return resolved;
}

function resolveSettingsValue(key, name, sourceFile, env, writeErr) {
  let id = "";
  let file;
  let from;
  if (name) {
    file = userSettingsFile(env);
    if (!file) return null;
    from = `pluginConfigs["${name}@*"] in ${file}`;
  } else {
    const install = resolveInstall(sourceFile);
    if (!install) return null;
    id = install.id;
    file = install.settingsFile;
    from = `pluginConfigs["${id}"] in ${file}`;
  }
  const text = readRegularFile(file);
  if (text === null) return null;
  const value = extractOption(text, { key, id, name, from, writeErr });
  if (value === null) return null;
  return { value, from };
}

function readRepoText(file, key, writeErr) {
  let fd;
  try {
    fd = openSync(
      file,
      constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0) | (constants.O_NONBLOCK ?? 0),
    );
    const fstat = fstatSync(fd);
    if (!fstat.isFile()) return undefined;
    if (!constants.O_NOFOLLOW) {
      const pstat = lstatSync(file);
      if (pstat.isSymbolicLink() || pstat.dev !== fstat.dev || pstat.ino !== fstat.ino) {
        writeErr(
          `hook-enabled: ${key}: skipped ${file}; a symlink, and the repository layer reads only regular files`,
        );
        return undefined;
      }
    }
    return readFileSync(fd, "utf8");
  } catch (err) {
    if (err?.code === "ELOOP") {
      writeErr(
        `hook-enabled: ${key}: skipped ${file}; a symlink, and the repository layer reads only regular files`,
      );
    }
    return undefined;
  } finally {
    if (fd !== undefined) {
      try {
        closeSync(fd);
      } catch {}
    }
  }
}

function readRepoValue(file, key, writeErr) {
  let text = readRepoText(file, key, writeErr);
  if (text === undefined) return undefined;
  if (text.startsWith("\uFEFF")) text = text.slice(1);
  const prefix = `${key}:`;
  for (const rawLine of text.split("\n")) {
    if (!rawLine.startsWith(prefix)) continue;
    let val = rawLine.slice(prefix.length);
    if (val.endsWith("\r")) val = val.slice(0, -1);
    const hashIdx = val.indexOf("#");
    if (hashIdx >= 0) val = val.slice(0, hashIdx);
    return val.trim();
  }
  return undefined;
}

function trimConventionLine(raw) {
  let s = raw.endsWith("\r") ? raw.slice(0, -1) : raw;
  if (s.length > CONVENTION_HOME_MAX_LINE) s = s.slice(0, CONVENTION_HOME_MAX_LINE);
  if (s.startsWith("\uFEFF")) s = s.slice(1);
  return s.trim();
}

export function isPureAgentsShim(text) {
  let seen = false;
  for (const rawLine of text.split("\n")) {
    const trimmed = trimConventionLine(rawLine);
    if (!trimmed) continue;
    if (trimmed !== "@AGENTS.md") return false;
    seen = true;
  }
  return seen;
}

function scanConventionLine(rawLine, state) {
  let line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
  if (line.length > CONVENTION_HOME_MAX_LINE) line = line.slice(0, CONVENTION_HOME_MAX_LINE);
  const trimmed = trimConventionLine(line);
  if (trimmed === CONVENTION_HOME_BEGIN) {
    if (state.inRegion) return true;
    state.inRegion = true;
    state.regions += 1;
    return false;
  }
  if (trimmed === CONVENTION_HOME_END) {
    state.inRegion = false;
    return false;
  }
  if (!state.inRegion) return false;
  if (trimmed === "declined") {
    state.declined = true;
    return false;
  }
  const firstTick = line.indexOf("`");
  const secondTick = firstTick >= 0 ? line.indexOf("`", firstTick + 1) : -1;
  if (secondTick > firstTick) {
    state.pointers += 1;
    if (state.pointers === 1) state.token = line.slice(firstTick + 1, secondTick);
  }
  return false;
}

function classifyConventionScan(state) {
  if (state.inRegion) return { state: "unterminated", token: "" };
  if (state.regions === 0) return { state: "none", token: "" };
  if (state.declined && state.pointers > 0) return { state: "mixed", token: "" };
  if (state.declined) return { state: "declined", token: "" };
  if (state.pointers === 0) return { state: "empty", token: "" };
  if (state.pointers === 1) return { state: "one", token: state.token };
  return { state: "many", token: "" };
}

export function scanConventionHome(text) {
  const state = { inRegion: false, regions: 0, pointers: 0, declined: false, token: "" };
  for (const rawLine of text.split("\n")) {
    if (scanConventionLine(rawLine, state)) return { state: "nested", token: "" };
  }
  return classifyConventionScan(state);
}

export function isValidConventionHome(token) {
  if (
    !token ||
    token.startsWith("/") ||
    token.startsWith("~") ||
    token.includes("\\") ||
    token.includes(":")
  ) {
    return false;
  }
  const stripped = token.replace(/\/+$/, "");
  if (!stripped) return false;
  for (const seg of stripped.split("/")) {
    if (!seg || seg === "." || seg === ".." || !CONVENTION_HOME_SEG_RE.test(seg)) return false;
    const bare = seg.replace(/\.+$/, "");
    if (bare.toLowerCase() === ".git") return false;
  }
  return true;
}

function readRegularFile(path) {
  let fd;
  try {
    fd = openSync(path, constants.O_RDONLY | (constants.O_NONBLOCK ?? 0));
    if (!fstatSync(fd).isFile()) return null;
    return readFileSync(fd, "utf8");
  } catch {
    return null;
  } finally {
    if (fd !== undefined) {
      try {
        closeSync(fd);
      } catch {}
    }
  }
}

function verifyConventionHomeDir(root, homeDir) {
  const target = join(root, homeDir);
  try {
    if (!statSync(target).isDirectory()) return null;
    const physRoot = toPosix(realpathSync(root));
    const physTarget = toPosix(realpathSync(target));
    const expected = physRoot === "/" ? `/${homeDir}` : `${physRoot}/${homeDir}`;
    return physTarget === expected ? homeDir : null;
  } catch {
    return null;
  }
}

function readAutomationConventionHome(root) {
  const autoPath = join(root, "automation.json");
  try {
    if (lstatSync(autoPath).isSymbolicLink()) return { state: "none", token: "" };
  } catch {
    return { state: "none", token: "" };
  }
  const text = readRegularFile(autoPath);
  if (text === null) return { state: "none", token: "" };
  let doc;
  try {
    doc = JSON.parse(text.replace(/^\uFEFF/, ""));
  } catch {
    return { state: "none", token: "" };
  }
  if (
    !isObject(doc) ||
    !isObject(doc.conventions) ||
    !Object.hasOwn(doc.conventions, "home") ||
    doc.conventions.home === null
  ) {
    return { state: "none", token: "" };
  }
  if (typeof doc.conventions.home !== "string") return { state: "invalid", token: "" };
  return { state: "one", token: doc.conventions.home };
}

function scanDocsConventionHome(root) {
  const agentsPath = join(root, "AGENTS.md");
  const claudePath = join(root, "CLAUDE.md");
  const agentsText = readRegularFile(agentsPath);
  let claudeText = readRegularFile(claudePath);
  if (agentsText !== null && claudeText !== null) {
    try {
      if (realpathSync(agentsPath) === realpathSync(claudePath)) claudeText = null;
    } catch {}
  }
  const agentsScan =
    agentsText === null ? { state: "none", token: "" } : scanConventionHome(agentsText);
  if (agentsScan.state !== "none") return agentsScan;
  if (claudeText !== null && !isPureAgentsShim(claudeText)) return scanConventionHome(claudeText);
  return { state: "none", token: "" };
}

export function resolveConventionHome(root) {
  if (!root) return "docs/conventions";
  const autoScan = readAutomationConventionHome(root);
  const chosen = autoScan.state === "none" ? scanDocsConventionHome(root) : autoScan;
  if (chosen.state === "none" || chosen.state === "empty") return "docs/conventions";
  if (chosen.state !== "one" || !isValidConventionHome(chosen.token)) return null;
  return verifyConventionHomeDir(root, chosen.token.replace(/\/+$/, ""));
}

function gitTopLevel(cwd, env) {
  try {
    return execFileSync("git", ["rev-parse", "--show-toplevel"], {
      cwd,
      env,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  } catch {
    return "";
  }
}

function validateHookArgs(plugin, key, defaultValue, writeErr) {
  if (typeof plugin !== "string" || !PLUGIN_RE.test(plugin)) {
    writeErr(`hook-enabled: plugin name "${plugin}" is not a plain name`);
    return false;
  }
  if (typeof key !== "string" || !KEY_RE.test(key)) {
    writeErr(`hook-enabled: key "${key}" is not a snake_case <name>_enabled key`);
    return false;
  }
  if (typeof defaultValue !== "boolean") {
    writeErr(`hook-enabled: ${key}: plugin default "${defaultValue}" is not true or false`);
    return false;
  }
  return true;
}

function interpretLayerFlag(raw, { security, key, from, writeErr }) {
  if (raw === "true") return 0;
  if (raw === "false") return security ? null : 1;
  reportDropped(key, raw, from, writeErr);
  return null;
}

function checkRepoHookLayer({ plugin, key, root, env, opts, security, writeErr }) {
  if (isNoRepositoryLayer(root, env.HOME ?? "")) return null;
  const home = opts.home === undefined ? resolveConventionHome(root) : opts.home;
  if (home === null) return null;
  const file = join(root, home, `${plugin}.yaml`);
  const repoVal = readRepoValue(file, key, writeErr);
  if (repoVal === undefined) return null;
  return interpretLayerFlag(repoVal, { security, key, from: file, writeErr });
}

function checkSettingsAndOptionLayers({ key, name, sourceFile, env, security, gitHook, writeErr }) {
  if (security || gitHook) {
    const setting = resolveSettingsValue(key, name, sourceFile, env, writeErr);
    const code =
      setting === null
        ? null
        : interpretLayerFlag(setting.value, { security: false, key, from: setting.from, writeErr });
    if (code !== null) return code;
  }
  if (gitHook) return null;
  const optionName = `CLAUDE_PLUGIN_OPTION_${key.toUpperCase()}`;
  const userVal = env[optionName] ?? "";
  return userVal === ""
    ? null
    : interpretLayerFlag(userVal, { security, key, from: optionName, writeErr });
}

function checkHigherHookLayers({
  key,
  name,
  sourceFile,
  platform,
  env,
  opts,
  security,
  gitHook,
  writeErr,
}) {
  if (security) {
    const managed = resolveManagedValue(
      { key, name, sourceFile, platform, writeErr },
      opts.managedFiles,
      opts.ownerCheck,
    );
    if (managed !== null) return managed === "true" ? 0 : 1;
  }
  return checkSettingsAndOptionLayers({ key, name, sourceFile, env, security, gitHook, writeErr });
}

export function resolveHookEnabled(plugin, key, defaultValue, opts = {}) {
  const writeErr = opts.stderr ?? ((msg) => process.stderr.write(`${msg}\n`));
  if (!validateHookArgs(plugin, key, defaultValue, writeErr)) return 2;

  const security = Boolean(opts.security);
  const gitHook = Boolean(opts.gitHook);
  const env = opts.env ?? process.env;
  const platform = opts.platform ?? process.platform;
  const sourceFile = opts.sourceFile ?? fileURLToPath(import.meta.url);
  const name = gitHook ? plugin : "";

  const root =
    opts.root === undefined
      ? gitHook
        ? gitTopLevel(opts.cwd ?? process.cwd(), env)
        : (env.CLAUDE_PROJECT_DIR ?? "")
      : opts.root;

  const higher = checkHigherHookLayers({
    key,
    name,
    sourceFile,
    platform,
    env,
    opts,
    security,
    gitHook,
    writeErr,
  });
  if (higher !== null) return higher;

  const repo = checkRepoHookLayer({ plugin, key, root, env, opts, security, writeErr });
  if (repo !== null) return repo;

  return defaultValue ? 0 : 1;
}

export function isHookEnabled(plugin, key, defaultValue, opts = {}) {
  return resolveHookEnabled(plugin, key, defaultValue, opts) !== 1;
}
