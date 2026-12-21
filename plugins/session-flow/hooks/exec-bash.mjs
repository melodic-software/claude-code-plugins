#!/usr/bin/env node
// GENERATED from lib/exec-bash.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawn, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, lstatSync, mkdtempSync, readdirSync, readFileSync, realpathSync, rmSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const SHELL_NAMES = new Set(["bash.exe", "sh.exe", "bash", "sh"]);

function pathApi(platform) {
  return platform === "win32" ? path.win32 : path.posix;
}

function isWslRelay(p) {
  const n = p.replaceAll("/", "\\").toLowerCase();
  return (
    n.endsWith("\\system32\\bash.exe") ||
    n.endsWith("\\sysnative\\bash.exe") ||
    n.includes("\\windowsapps\\")
  );
}

function acceptBash(p, platform, exists) {
  if (!p || !exists(p)) return false;
  if (!SHELL_NAMES.has(pathApi(platform).basename(p).toLowerCase())) return false;
  return !(platform === "win32" && isWslRelay(p));
}

function firstExisting(candidates, platform, exists) {
  return candidates.find((candidate) => acceptBash(candidate, platform, exists)) ?? null;
}

const OPTION_NAME = /^[A-Z0-9_]+$/;
const ONE_NAME = "needs the CLAUDE_PLUGIN_OPTION_ suffix (A-Z, digits, underscore)";
const NAME_LIST = "needs a comma-separated list of CLAUDE_PLUGIN_OPTION_ suffixes (A-Z, digits, underscore)";

function oneName(value) {
  return value && !value.startsWith("-") && OPTION_NAME.test(value) ? [value] : null;
}

function nameList(value) {
  if (!value || value.startsWith("-")) return null;
  const names = value.split(",");
  return names.every((name) => OPTION_NAME.test(name)) ? names : null;
}

function literal(value) {
  return value || null;
}

function directory(value) {
  return value === undefined || value.startsWith("-") ? null : value;
}

function pattern(value) {
  if (!value || value.startsWith("-")) return null;
  try {
    return new RegExp(value, "m");
  } catch {
    return null;
  }
}

const WRITE_TOOLS = new Set(["Write", "Edit", "MultiEdit"]);

function callList(calls) {
  if (Array.isArray(calls)) return calls;
  return calls && typeof calls === "object" ? Object.values(calls) : [];
}

export function batchWrites(re, input) {
  let calls;
  try {
    calls = JSON.parse(input.toString("utf8"))?.tool_calls;
  } catch {
    return true;
  }
  return callList(calls).some((call) => {
    const file = WRITE_TOOLS.has(call?.tool_name) ? call.tool_input?.file_path : undefined;
    return typeof file === "string" && re.test(file);
  });
}

function writtenPaths(tools, input) {
  const payload = JSON.parse(input.toString("utf8"));
  const list = callList(payload?.tool_calls);
  return (list.length > 0 ? list : [payload])
    .filter((call) => tools.includes(call?.tool_name))
    .map((call) => call.tool_input?.file_path)
    .filter((file) => typeof file === "string");
}

const EOL_ENV_UNKNOWN = ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_ATTR_SOURCE", "GIT_CONFIG", "GIT_CONFIG_COUNT", "GIT_CONFIG_PARAMETERS"];
const CONFIG_REDIRECT = /^\s*(?:attributesfile|worktree)\s*=|^\s*\[\s*include/im;
const EOL_VALUE = /eol=(crlf|lf)(?=\s|$)/gi;

function readKnown(file, ctx) {
  if (!ctx.fs.isFile(file)) return "";
  return ctx.fs.read(file)?.toString("latin1") ?? null;
}

function gitDirOf(dir, ctx) {
  const dotGit = path.join(dir, ".git");
  const st = ctx.fs.lstat(dotGit);
  if (st?.isDirectory()) return ctx.fs.isFile(path.join(dotGit, "HEAD")) ? dotGit : undefined;
  if (!st) return undefined;
  const target = /^gitdir: (.+?)\s*$/m.exec(readKnown(dotGit, ctx) ?? "")?.[1];
  return target ? path.resolve(dir, target) : null;
}

function repoSources(file, ctx) {
  let dir;
  try {
    dir = realpathSync(path.dirname(file));
  } catch {
    return null;
  }
  const attrs = [];
  for (;;) {
    attrs.push(path.join(dir, ".gitattributes"));
    const gitDir = gitDirOf(dir, ctx);
    if (gitDir === null) return null;
    if (gitDir) {
      const common = readKnown(path.join(gitDir, "commondir"), ctx)?.trim();
      const dirs = common ? [gitDir, path.resolve(gitDir, common)] : [gitDir];
      attrs.push(...dirs.map((d) => path.join(d, "info", "attributes")));
      return { attrs, configs: dirs.flatMap((d) => [path.join(d, "config"), path.join(d, "config.worktree")]) };
    }
    const up = path.dirname(dir);
    if (up === dir) return { attrs: [], configs: [] };
    dir = up;
  }
}

function systemEtcDirs(ctx) {
  const api = pathApi(ctx.platform);
  const bins = pathCandidates(ctx.env, ctx.platform, "git").filter(ctx.fs.isFile).map((git) => api.dirname(git));
  const bash = resolveBash(ctx.env, ctx.platform, ctx.fs.isFile);
  if (bash) bins.push(api.dirname(bash));
  const etc = bins.flatMap((bin) => [api.join(bin, "..", "etc"), api.join(bin, "..", "..", "etc")]);
  if (ctx.platform === "win32") return ctx.env.ProgramData ? [...etc, api.join(ctx.env.ProgramData, "Git")] : etc;
  return [...etc, "/etc", "/usr/local/etc", "/opt/homebrew/etc"];
}

function userSources(ctx) {
  const { env } = ctx;
  const named = [env.HOME, env.USERPROFILE, env.XDG_CONFIG_HOME, env.GIT_CONFIG_GLOBAL, env.GIT_CONFIG_SYSTEM];
  if (ctx.platform === "win32" && named.some((v) => v?.startsWith("/"))) return null;
  const homes = [env.HOME, env.USERPROFILE].filter(Boolean);
  const xdg = env.XDG_CONFIG_HOME ? [env.XDG_CONFIG_HOME] : homes.map((h) => path.join(h, ".config"));
  const attrs = xdg.map((x) => path.join(x, "git", "attributes"));
  const configs = env.GIT_CONFIG_GLOBAL ? [env.GIT_CONFIG_GLOBAL] : [...homes.map((h) => path.join(h, ".gitconfig")), ...xdg.map((x) => path.join(x, "git", "config"))];
  const etc = env.GIT_CONFIG_NOSYSTEM && env.GIT_ATTR_NOSYSTEM ? [] : systemEtcDirs(ctx);
  if (!env.GIT_ATTR_NOSYSTEM) attrs.push(...etc.map((d) => path.join(d, "gitattributes")));
  if (env.GIT_CONFIG_SYSTEM) configs.push(env.GIT_CONFIG_SYSTEM);
  else if (!env.GIT_CONFIG_NOSYSTEM) configs.push(...etc.flatMap((d) => [path.join(d, "gitconfig"), path.join(d, "config")]));
  return { attrs, configs };
}

function eolRules(file, ctx) {
  if (EOL_ENV_UNKNOWN.some((key) => ctx.env[key] !== undefined)) return null;
  const repo = repoSources(file, ctx);
  if (repo === null) return null;
  if (repo.configs.length === 0) return new Set();
  const user = userSources(ctx);
  if (user === null) return null;
  const configs = [...repo.configs, ...user.configs].map((f) => readKnown(f, ctx));
  if (configs.some((text) => text === null || CONFIG_REDIRECT.test(text))) return null;
  const rules = new Set();
  for (const text of [...repo.attrs, ...user.attrs].map((f) => readKnown(f, ctx))) {
    if (text === null) return null;
    for (const m of text.matchAll(EOL_VALUE)) rules.add(m[1].toLowerCase());
  }
  return rules;
}

function crlfOnly(body) {
  if (body.includes(0) || (body.length > 0 && body.at(-1) !== 0x0a)) return false;
  return body.every((byte, i) => byte !== 0x0a || body[i - 1] === 0x0d);
}

export function eolWorkPossible(file, ctx) {
  if (!pathApi(ctx.platform).isAbsolute(file) || !ctx.fs.isFile(file)) return true;
  const body = ctx.fs.read(file);
  const rules = body === null ? null : eolRules(file, ctx);
  if (rules === null) return true;
  if (rules.size === 0 || (!rules.has("crlf") && !body.includes(0x0d))) return false;
  return rules.has("lf") || !crlfOnly(body);
}

export function eolWork(tools, input, ctx) {
  let files;
  try {
    files = writtenPaths(tools, input);
  } catch {
    return true;
  }
  return files.some((file) => eolWorkPossible(file, ctx));
}

const optionValues = (names, env) => names.map((name) => env[`CLAUDE_PLUGIN_OPTION_${name}`]);
const unsetOrTrue = (v) => v === undefined || v === "" || v === "true";

const FLAGS = {
  "--require-true": {
    phase: "env",
    parse: oneName,
    problem: ONE_NAME,
    open: (names, env) => optionValues(names, env)[0] === "true",
  },
  "--run-if-unset-or-true": {
    phase: "env",
    parse: oneName,
    problem: ONE_NAME,
    open: (names, env) => unsetOrTrue(optionValues(names, env)[0]),
  },
  "--run-if-any-set": {
    phase: "any",
    parse: nameList,
    problem: NAME_LIST,
    open: (names, env) => optionValues(names, env).some((v) => v !== undefined && v !== ""),
  },
  "--run-if-settings-mention": {
    phase: "any",
    parse: literal,
    problem: "needs non-empty text to look for in settings files",
    open: (text, env, ctx) => settingsMention(text, { ...ctx, env }),
  },
  "--skip-unless-stdin-contains": {
    phase: "stdin",
    parse: literal,
    problem: "needs non-empty text to look for in stdin",
    onStall: false,
    open: (text, input) => input.includes(text),
  },
  "--skip-unless-batch-writes": {
    phase: "stdin",
    parse: pattern,
    problem: "needs a regular expression for the written file paths",
    onStall: false,
    open: (re, input) => batchWrites(re, input),
  },
  "--skip-unless-eol-work": {
    phase: "stdin",
    parse: (value) => (value && /^[A-Za-z]+(,[A-Za-z]+)*$/.test(value) ? value.split(",") : null),
    problem: "needs a comma-separated list of the tool names whose tool_input.file_path the script normalizes",
    onStall: true,
    open: (tools, input, ctx) => eolWork(tools, input, ctx),
  },
  "--skip-unless-marker": {
    phase: "stdin",
    parse: literal,
    problem: "needs the marker subdirectory name",
    onStall: true,
    open: (subdir, input, ctx) => !markerSkips(subdir, input, ctx),
  },
  "--marker-root": {
    phase: "config",
    parse: directory,
    problem: "needs a directory (empty means none)",
  },
  "--bps-seed": {
    phase: "stdin",
    parse: literal,
    problem: "needs the path of the hook-utils.sh the script sources",
    onStall: true,
    open: () => true,
  },
};

const USAGE = "usage: node exec-bash.mjs [--FLAG VALUE]... <script> [args...] (flags: the FLAGS and SWITCHES tables in exec-bash.mjs)";

const SWITCHES = { "--fail-closed": "failClosed", "--require-verdict": "requireVerdict" };

export const VERDICT_ENV = "EXEC_BASH_VERDICT_FILE";

export function parseLaunchArgs(argv) {
  const gates = [];
  const switches = { failClosed: false, requireVerdict: false };
  let i = 0;
  while (i < argv.length && (Object.hasOwn(SWITCHES, argv[i]) || Object.hasOwn(FLAGS, argv[i]))) {
    if (Object.hasOwn(SWITCHES, argv[i])) {
      switches[SWITCHES[argv[i]]] = true;
      i += 1;
      continue;
    }
    const flag = argv[i];
    const value = FLAGS[flag].parse(argv[i + 1]);
    if (value === null) return { error: `usage: ${flag} ${FLAGS[flag].problem}` };
    gates.push({ flag, value });
    i += 2;
  }
  const script = argv[i];
  if (!script) return { error: USAGE };
  return { gates, ...switches, script, args: argv.slice(i + 1) };
}

const ofPhase = (gates, phase) => gates.filter((gate) => FLAGS[gate.flag].phase === phase);

function withDefaults(gates, ctx) {
  const markerRoot = gates.find((gate) => gate.flag === "--marker-root")?.value ?? "";
  return { env: process.env, platform: process.platform, uid: process.getuid?.(), script: "", fs: DISK, markerRoot, ...ctx };
}

export function optionGateOpen(gates, env, ctx = {}) {
  const c = withDefaults(gates, { ...ctx, env });
  const any = ofPhase(gates, "any");
  return (
    ofPhase(gates, "env").every((gate) => FLAGS[gate.flag].open(gate.value, env, c)) &&
    (any.length === 0 || any.some((gate) => FLAGS[gate.flag].open(gate.value, env, c)))
  );
}

export function needsStdin(gates) {
  return ofPhase(gates, "stdin").length > 0;
}

export function stdinGateOpen(gates, input, ctx = {}) {
  const c = withDefaults(gates, ctx);
  return ofPhase(gates, "stdin").every((gate) => FLAGS[gate.flag].open(gate.value, input, c));
}

export function stdinStallOpen(gates) {
  return ofPhase(gates, "stdin").every((gate) => FLAGS[gate.flag].onStall);
}

export function stdinIdleMs(env) {
  const raw = env.CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT ?? "";
  const seconds = /^[0-9]+(\.[0-9]+)?$/.test(raw) ? Number(raw) : 0;
  return seconds >= 0.00001 ? seconds * 1000 : 2000;
}

export function readStdin(idleMs, stream = process.stdin) {
  return new Promise((resolve) => {
    const chunks = [];
    let timer;
    const done = (stalled) => {
      clearTimeout(timer);
      resolve({ input: Buffer.concat(chunks), stalled });
    };
    const arm = () => {
      clearTimeout(timer);
      timer = setTimeout(() => {
        stream.destroy();
        done(true);
      }, idleMs);
    };
    stream.on("data", (chunk) => {
      chunks.push(chunk);
      arm();
    });
    stream.on("end", () => done(false));
    stream.on("error", () => done(false));
    arm();
  });
}

const orElse = (fn, fallback) => (p) => {
  try {
    return fn(p);
  } catch {
    return fallback();
  }
};

const isFile = orElse((p) => statSync(p).isFile(), () => false);

const DISK = {
  isFile,
  isDir: orElse((p) => statSync(p).isDirectory(), () => false),
  lstat: orElse((p) => lstatSync(p), () => null),
  read: orElse((p) => readFileSync(p), () => null),
  list: orElse((p) => readdirSync(p), () => []),
};

function msysRoot(ctx) {
  if (!("msys" in ctx)) {
    const bash = resolveBash(ctx.env, "win32", ctx.fs.isFile);
    ctx.msys = (bash && /^(.*)[\\/](?:usr[\\/])?bin[\\/][^\\/]+$/i.exec(bash)?.[1]) || null;
  }
  return ctx.msys;
}

export function bashPaths(p, ctx) {
  if (ctx.platform !== "win32" || !p.startsWith("/")) return [p];
  const drive = /^\/([A-Za-z])(?:\/|$)/.exec(p);
  if (drive) return [`${drive[1]}:/${p.slice(3)}`];
  const root = msysRoot(ctx);
  return root ? [`${root}${p}`] : [];
}

const MANAGED_PRIMARIES = [
  "/Library/Application Support/ClaudeCode/managed-settings.json",
  "C:/Program Files/ClaudeCode/managed-settings.json",
  "/etc/claude-code/managed-settings.json",
];
const CACHE = "/plugins/cache/";

export function userSettingsFile(script) {
  const norm = String(script ?? "").replaceAll("\\", "/");
  if (!norm.startsWith("/") && !/^[A-Za-z]:\//.test(norm)) return null;
  const at = norm.lastIndexOf(CACHE);
  if (at === -1) return null;
  const rest = norm.slice(at + CACHE.length).split("/");
  if (rest.length < 3 || !rest[0] || !rest[1] || !rest[2]) return null;
  return `${norm.slice(0, at)}/settings.json`;
}

export function settingsMention(text, ctx = {}) {
  const c = withDefaults([], ctx);
  const user = c.script ? userSettingsFile(c.script) : null;
  const files = user ? bashPaths(user, c) : [];
  for (const primary of MANAGED_PRIMARIES) {
    for (const file of bashPaths(primary, c)) {
      const dir = `${file.slice(0, file.lastIndexOf("/"))}/managed-settings.d`;
      const dropIns = c.fs.list(dir).filter((e) => !e.startsWith(".") && e.toLowerCase().endsWith(".json"));
      files.push(file, ...dropIns.map((e) => `${dir}/${e}`));
    }
  }
  return files.some((f) => c.fs.isFile(f) && (c.fs.read(f)?.includes(text) ?? false));
}

const SPACE = "[ \\t\\n\\v\\f\\r]*";
const SESSION_FIELD = `"session_id"${SPACE}:${SPACE}"([^"\\\\]*)"`;
const SESSION_ANCHORED = new RegExp(`^${SPACE}\\{${SPACE}${SESSION_FIELD}`);
const SESSION_ANYWHERE = new RegExp(SESSION_FIELD);

export function payloadSessionId(input) {
  const nul = input.indexOf(0);
  const text = (nul === -1 ? input : input.subarray(0, nul)).toString("latin1");
  return (SESSION_ANCHORED.exec(text) ?? SESSION_ANYWHERE.exec(text))?.[1] ?? "";
}

const DATA_PLACEHOLDER = "${CLAUDE_PLUGIN_DATA}";
function markerSkips(subdir, input, ctx) {
  const session = payloadSessionId(input);
  if (!session || /[^\x20-\x7e]/.test(session)) return false;
  const base = session.replace(/[^a-zA-Z0-9_-]/g, "_");
  const rooted = ctx.markerRoot && ctx.markerRoot !== DATA_PLACEHOLDER;
  const rootDirs = rooted ? bashPaths(`${ctx.markerRoot}/${subdir}`, ctx) : [];
  const tmpRoots = [ctx.env.TMPDIR || "/tmp"];
  if (ctx.platform === "win32") tmpRoots.push(ctx.env.TEMP, ctx.env.TMP);
  const tmpDirs = tmpRoots.filter(Boolean).flatMap((t) => bashPaths(`${t}/disk-hygiene-${subdir}`, ctx));
  const trusted = (d) => rootDirs.includes(d) || (ctx.platform !== "win32" && ownedMarkerDir(d, ctx));
  const marked = [...rootDirs, ...tmpDirs].filter((d) => ctx.fs.isFile(`${d}/${base}.launched`));
  if (marked.length > 0) return marked.every((d) => trusted(d) && launchSeen(`${d}/${base}`, ctx));
  if (rootDirs.some((d) => ctx.fs.isDir(d))) return true;
  return ctx.platform !== "win32" && tmpDirs.some((d) => ownedMarkerDir(d, ctx));
}

const LAUNCH_TOKEN = /^[0-9]{1,15}-[0-9]{1,10}-[0-9]{1,5}\n?$/;

function launchSeen(base, ctx) {
  const launched = ctx.fs.read(`${base}.launched`);
  if (launched === null || !LAUNCH_TOKEN.test(launched.toString("latin1"))) return false;
  const seen = ctx.fs.isFile(`${base}.seen`) ? ctx.fs.read(`${base}.seen`) : null;
  return seen !== null && seen.equals(launched);
}

function ownedMarkerDir(p, ctx) {
  if (ctx.uid === undefined) return ctx.fs.isDir(p);
  const st = ctx.fs.lstat(p);
  return Boolean(st?.isDirectory()) && st.uid === ctx.uid;
}

function pathCandidates(env, platform, name = "bash") {
  const api = pathApi(platform);
  const exe = platform === "win32" ? `${name}.exe` : name;
  return (env.PATH ?? env.Path ?? "")
    .split(api.delimiter)
    .map((entry) => (platform === "win32" ? entry.replace(/^"(.*)"$/, "$1") : entry))
    .filter((entry) => api.isAbsolute(entry))
    .map((entry) => api.join(entry, exe));
}

export function resolveTool(name, env, platform, exists) {
  return pathCandidates(env, platform, name).find((p) => exists(p)) ?? null;
}

export function resolveBash(env, platform, exists) {
  if (platform === "win32") {
    const fromEnv = env.CLAUDE_CODE_GIT_BASH_PATH;
    if (acceptBash(fromEnv, platform, exists)) return fromEnv;
    const roots = [
      env.ProgramFiles,
      env["ProgramFiles(x86)"],
      env.LOCALAPPDATA ? path.win32.join(env.LOCALAPPDATA, "Programs") : "",
    ].filter(Boolean);
    const candidates = roots.flatMap((root) => [
      path.win32.join(root, "Git", "bin", "bash.exe"),
      path.win32.join(root, "Git", "usr", "bin", "bash.exe"),
    ]);
    return firstExisting([...candidates, ...pathCandidates(env, platform)], platform, exists);
  }
  return firstExisting([...pathCandidates(env, platform), "/bin/bash", "/usr/bin/bash"], platform, exists);
}

const WINDOWS_FIX =
  "Set CLAUDE_CODE_GIT_BASH_PATH to Git's bash.exe (System32\\bash.exe is the WSL relay and is never used).";

const NOT_RUN = ({ name }) => `exec-bash: ${name} did not run, so this hook enforces nothing:`;

const FAILURE_LINES = {
  "no-bash": (c) =>
    `${NOT_RUN(c)} no bash found. ${c.platform === "win32" ? WINDOWS_FIX : "Install bash or put bash on PATH."}`,
  spawn: (c) => `${NOT_RUN(c)} could not start ${c.bash}: ${c.detail}`,
  signal: (c) =>
    `exec-bash: ${c.name} was killed by ${c.detail} before it finished, so it enforced nothing for this call.`,
  usage: (c) => `exec-bash: the launcher itself was called wrongly, so no hook ran: ${c.detail}`,
  deny: (c) => `exec-bash: ${c.name} failed (${c.detail}), so this call is blocked (--fail-closed).`,
  "no-verdict": (c) =>
    `exec-bash: ${c.name} ${c.detail || "exited 0 without writing its verdict marker"}, so this call is blocked (--require-verdict).`,
};

export function failureLine(kind, { script = "", bash = "", platform = "", detail = "" } = {}) {
  const name = script.split(/[\\/]/).pop();
  return FAILURE_LINES[kind]({ name, bash, platform, detail }).replace(/\s+/g, " ").trim();
}

function fail(line, code = 1) {
  process.stderr.write(`${line}\n`);
  process.exit(code);
}

function childFailure(parsed, ctx, kind, detail) {
  if (parsed.failClosed) fail(failureLine("deny", { ...ctx, detail: kind === "spawn" ? `could not start: ${detail}` : detail }), 2);
  fail(failureLine(kind, { ...ctx, detail }));
}

export const BPS_SEED_ENV = ["HOOK_BPS_SEED_KEY", "HOOK_BPS_SEED_VAL"];
// A seeded value stays under the 32,767 characters a Windows environment variable holds:
// https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-setenvironmentvariable
const BPS_SEED_MAX_CMD = 8192;
const BPS_SEED_MAX_LIST = 24576;
const BPS_SEED_TIMEOUT_MS = 5000;
export const bpsSeedPlatform = (platform) => platform === "win32";
const BPS_LIST_HOLDERS = new Set([
  "Block",
  "Subshell",
  "IfClause",
  "WhileClause",
  "ForClause",
  "CaseClause",
  "FuncDecl",
  "TimeClause",
  "CoprocClause",
]);

/** The sha256 of the HOOK_BPS_JQ program bpsTree reproduces; a library whose program differs seeds nothing. */
export const BPS_JQ_SHA256 = "02d93d28779d53c937a9a47417f9827c7d7431e00407118a6637adb90bf768ad";

const bpsShape = (ok, what) => {
  if (!ok) throw new Error(`bps tree: unexpected ${what}`);
};
const bpsNum = (v) => {
  bpsShape(typeof v === "number" && Number.isFinite(v), "offset");
  return v;
};
const bpsStr = (v) => {
  bpsShape(typeof v === "string", "value");
  return v;
};
const jqAlt = (v, d) => (v === null || v === undefined || Object.is(v, false) ? d : v);
const bpsList = (v) => {
  const a = jqAlt(v, []);
  bpsShape(Array.isArray(a), "list");
  return a;
};
const bpsParts = (w) => (w === null || w === undefined ? [] : bpsList(w.Parts));
const bpsOff = (o, k) => bpsNum(o?.[k]?.Offset);
const stableBy = (items, key) =>
  items
    .map((it, i) => ({ it, i, k: key(it) }))
    .sort((a, b) => {
      for (let j = 0; j < a.k.length; j++) if (a.k[j] !== b.k[j]) return a.k[j] - b.k[j];
      return a.i - b.i;
    })
    .map((e) => e.it);

const litText = (s) => bpsStr(s).replace(/\\\n/g, "").replace(/\\([\s\S])/g, "$1");
const dqText = (s) => bpsStr(s).replace(/\\\n/g, "").replace(/\\(["\\$`])/g, "$1");
const bpsSpan = (o) => ["S", `${bpsOff(o, "Pos")}:${bpsOff(o, "End")}`];

function appendBpsPart(p, out) {
  if (p.Type === "Lit") out.push(["L", litText(p.Value)]);
  else if (p.Type === "SglQuoted") out.push([p.Dollar ? "A" : "L", bpsStr(jqAlt(p.Value, ""))]);
  else if (p.Type === "DblQuoted") for (const d of bpsParts(p)) out.push(d.Type === "Lit" ? ["L", dqText(d.Value)] : bpsSpan(d));
  else out.push(bpsSpan(p));
}

function bpsPieces(w) {
  const out = [];
  for (const p of bpsParts(w)) appendBpsPart(p, out);
  return out;
}
const isQuotedPart = (p) => p.Type === "SglQuoted" || p.Type === "DblQuoted";
const hasQuoted = (w) => bpsParts(w).some(isQuotedPart);
const hasPlain = (w) => bpsParts(w).some((p) => !isQuotedPart(p));
const hasEsc = (w) =>
  bpsParts(w).some(
    (p) =>
      p.Type === "Lit" &&
      (bpsStr(p.Value).includes("\\") || bpsOff(p, "End") - bpsOff(p, "Pos") !== Buffer.byteLength(p.Value, "utf8")),
  );
const prov = (w) => (hasQuoted(w) || hasEsc(w) ? (hasQuoted(w) && !hasPlain(w) ? 2 : 1) : 0);
const emitWord = (q, ps) => [q, ps.length, ...ps.flat()];
const bpsWord = (w) => emitWord(prov(w), bpsPieces(w));
const textWord = (s) => emitWord(0, [["L", s]]);
const spanWord = (o) => emitWord(0, [bpsSpan(o)]);

function bpsAssign(a) {
  if (a.Array !== null && a.Array !== undefined) return spanWord(a);
  if (a.Naked) {
    if (a.Name) return textWord(bpsStr(a.Name.Value));
    if (a.Value) return bpsWord(a.Value);
    return spanWord(a);
  }
  const v = jqAlt(a.Value, { Parts: [] });
  const end = a.Value === null || a.Value === undefined ? bpsOff(a, "End") : bpsNum(jqAlt(a.Value?.Pos?.Offset, bpsOff(a, "End")));
  return emitWord(prov(v), [["S", `${bpsOff(a, "Pos")}:${end}`], ...bpsPieces(v)]);
}

const CLOSERS = { Block: "}", Subshell: ")", IfClause: "fi", WhileClause: "done", ForClause: "done", CaseClause: "esac" };

function bpsArgv(c) {
  if (c === null || c === undefined) return [];
  switch (c.Type) {
    case "CallExpr":
      return stableBy(
        [
          ...bpsList(c.Assigns).map((a) => ({ o: bpsOff(a, "Pos"), w: bpsAssign(a) })),
          ...bpsList(c.Args).map((w) => ({ o: bpsOff(w, "Pos"), w: bpsWord(w) })),
        ],
        (e) => [e.o],
      ).map((e) => e.w);
    case "DeclClause":
      return [textWord(bpsStr(c.Variant?.Value)), ...bpsList(c.Args).map(bpsAssign)];
    case "LetClause":
      return [textWord("let"), ...bpsList(c.Exprs).map(spanWord)];
    case "TestClause":
      return [textWord("[["), spanWord(c.X), textWord("]]")];
    case "ForClause":
      if (c.Loop?.Type !== "WordIter") return [];
      return [textWord("for"), textWord(bpsStr(c.Loop.Name?.Value)), textWord("in"), ...bpsList(c.Loop.Items).map(bpsWord)];
    case "CaseClause":
      return [textWord("case"), bpsWord(c.Word), textWord("in")];
    default:
      return [];
  }
}

const redirOp = (o) => (o === "&>" ? ">" : o === "&>>" ? ">>" : bpsStr(o));
const opaque = (w) => (bpsParts(w).length === 1 && bpsParts(w)[0].Type === "ProcSubst" ? 1 : 0);
const bpsRedir = (r) => [redirOp(r.Op), jqAlt(r.N?.Value, ""), prov(r.Word), opaque(r.Word), ...bpsWord(r.Word)];

function bpsStmt(s) {
  const a = bpsArgv(s.Cmd);
  const r = bpsList(s.Redirs);
  const closer = () => CLOSERS[bpsStr(s.Cmd.Type)] ?? ")";
  const w = a.length > 0 ? a : s.Cmd !== null && s.Cmd !== undefined && r.length > 0 ? [textWord(closer())] : [];
  if (w.length === 0) return null;
  return { o: bpsOff(s, "Pos"), t: ["G", w.length, r.length, ...w.flat(), ...r.flatMap(bpsRedir)] };
}

const stripQuotes = (w) =>
  bpsParts(w)
    .map((p) => (p.Type === "Lit" ? litText(p.Value) : jqAlt(p.Value, bpsList(p.Parts).map((x) => jqAlt(x.Value, "")).join(""))))
    .map(bpsStr)
    .join("");

function jqObjects(node, out = []) {
  if (Array.isArray(node)) for (const v of node) jqObjects(v, out);
  else if (node !== null && typeof node === "object") {
    out.push(node);
    for (const v of Object.values(node)) jqObjects(v, out);
  }
  return out;
}

const isHeredocOp = (o) => o.Op === "<<" || o.Op === "<<-";

function shellQuote(v) {
  bpsShape(typeof v === "string" || Number.isInteger(v), "scalar");
  return `'${String(v).replaceAll("'", "'\\''")}'`.replaceAll("\n", () => "'$'\\n''").replaceAll("\r", () => "'$'\\r''");
}

/** HOOK_BPS_JQ (lib/hook-utils.sh) over a tree shfmt --to-json emits; a tree whose shape it checks and does not expect throws, and bpsSeed then seeds nothing. */
export function bpsTree(tree) {
  const all = jqObjects(tree);
  const bodies = all
    .filter((o) => o.Hdoc?.Pos !== null && o.Hdoc?.Pos !== undefined)
    .map((o) => [bpsOff(o.Hdoc, "Pos"), bpsOff(o.Hdoc, "End")]);
  const segs = all
    .filter((o) => (Object.hasOwn(o, "Cmd") || Object.hasOwn(o, "Redirs")) && !Object.hasOwn(o, "Type"))
    .map(bpsStmt)
    .filter(Boolean)
    .map((s) => ({ ...s, k: bodies.some(([a, b]) => s.o >= a && s.o < b) ? 1 : 0 }));
  const subs = all
    .filter((o) => (o.Type === "CmdSubst" && !o.Backquotes) || o.Type === "ProcSubst")
    .map((o) => [bpsOff(o, "Pos"), bpsOff(o, "End")]);
  const multiline = all
    .filter(
      (o) =>
        o.Pos?.Line !== null &&
        o.Pos?.Line !== undefined &&
        o.End?.Line !== null &&
        o.End?.Line !== undefined &&
        bpsNum(o.End.Line) > bpsNum(o.Pos.Line) &&
        !(
          ((Object.hasOwn(o, "Cmd") || Object.hasOwn(o, "Redirs")) && !Object.hasOwn(o, "Type")) ||
          o.Type === "BinaryCmd" ||
          (isHeredocOp(o) && o.Word !== null && o.Word !== undefined) ||
          (Object.hasOwn(o, "Patterns") && !Object.hasOwn(o, "Type")) ||
          BPS_LIST_HOLDERS.has(o.Type)
        ),
    )
    .map((o) => [bpsOff(o, "Pos"), o.Pos.Line]);
  const dqEsc = (w) =>
    bpsParts(w).some((p) => p.Type === "DblQuoted" && bpsParts(p).some((x) => x.Type === "Lit" && bpsStr(x.Value).includes("\\")));
  const heredocs = all
    .filter((o) => isHeredocOp(o) && o.Word !== null && o.Word !== undefined)
    .map((o) => {
      const op = bpsOff(o, "OpPos");
      const ln = o.OpPos.Line;
      const inner = subs.filter(([a, b]) => a < op && op < b).map(([, b]) => b);
      return {
        o: op,
        t: [
          "H",
          bpsNum(jqAlt(o.Hdoc?.Pos?.Offset, -1)),
          op,
          hasQuoted(o.Word) || hasEsc(o.Word) ? 1 : 0,
          o.Op === "<<-" ? 1 : 0,
          stripQuotes(o.Word),
          inner.length > 0 ? Math.min(...inner) : -1,
          dqEsc(o.Word) ? 1 : 0,
          multiline.some(([p, l]) => p > op && l === ln) ? 1 : 0,
        ],
      };
    });
  const arrays = all.filter((o) => o.Array !== null && o.Array !== undefined).map((o) => ["Y", bpsOff(o, "End")]);
  return [
    ...stableBy(segs, (s) => [s.k, s.o]).flatMap((s) => s.t),
    ...stableBy(heredocs, (h) => [h.o]).flatMap((h) => h.t),
    ...(all.some((o) => o.Type === "ExtGlob") ? ["E"] : []),
    ...stableBy(arrays, (y) => [y[1]]).flat(),
    ...all
      .filter((o) => o.Type === "CmdSubst" && o.Backquotes)
      .flatMap((o) => ["B", bpsOff(o, "Pos"), bpsOff(o, "End"), jqObjects(o).some(isHeredocOp) ? 1 : 0]),
  ]
    .map(shellQuote)
    .join(" ");
}

export function bpsSeed(input, libPath, run = spawnSync, resolve = (name) => resolveTool(name, process.env, process.platform, isFile)) {
  let command;
  try {
    const payload = JSON.parse(input.toString("utf8"));
    if (payload?.tool_name !== "Bash" && payload?.tool_name !== "PowerShell") return null;
    command = payload.tool_input?.command;
  } catch {
    return null;
  }
  if (typeof command !== "string" || command.length > BPS_SEED_MAX_CMD || /[^\x01-\x7f]/.test(command)) return null;
  let program;
  try {
    program = readFileSync(libPath, "utf8").match(/^HOOK_BPS_JQ='([^']*)'/m)?.[1];
  } catch {
    return null;
  }
  if (!program || createHash("sha256").update(program).digest("hex") !== BPS_JQ_SHA256) return null;
  const shfmt = resolve("shfmt");
  if (!shfmt || !resolve("jq")) return null;
  const json = run(shfmt, ["-ln", "bash", "--to-json"], { timeout: BPS_SEED_TIMEOUT_MS, windowsHide: true, maxBuffer: 64 << 20, input: command });
  if (json.error || json.status !== 0) return null;
  let value;
  try {
    value = bpsTree(JSON.parse(json.stdout.toString("utf8")));
  } catch {
    return null;
  }
  if (value.length > BPS_SEED_MAX_LIST || value.includes("\0")) return null;
  return { key: command, value };
}

const MSYS_SIGNALS = { 1: "SIGHUP", 2: "SIGINT", 3: "SIGQUIT", 6: "SIGABRT", 9: "SIGKILL", 11: "SIGSEGV", 14: "SIGALRM", 15: "SIGTERM" };

export function msysSignal(code, platform, failClosed) {
  if (!failClosed || platform !== "win32" || !Number.isInteger(code) || code < 0x100 || code > 0x4000 || (code & 0xff) !== 0) return null;
  const n = code >> 8;
  return MSYS_SIGNALS[n] ?? `signal ${n}`;
}

async function readAndGateStdin(gates, gateCtx) {
  if (!needsStdin(gates)) return { input: null, seed: null, holdOpen: false };
  const read = await readStdin(stdinIdleMs(process.env));
  const open = read.stalled ? stdinStallOpen(gates) : stdinGateOpen(gates, read.input, gateCtx);
  if (!open) process.exit(0);
  const seedGate = gates.find((gate) => gate.flag === "--bps-seed");
  const seed = seedGate && !read.stalled ? bpsSeed(read.input, seedGate.value) : null;
  return { input: read.input, seed, holdOpen: Boolean(seedGate) && read.stalled };
}

function createVerdictMarker(ctx) {
  let dir;
  try {
    dir = mkdtempSync(path.join(tmpdir(), "exec-bash-verdict-"));
  } catch (err) {
    fail(failureLine("no-verdict", { ...ctx, detail: `could not get a verdict marker (${err.message})` }), 2);
  }
  process.on("exit", () => {
    try {
      rmSync(dir, { recursive: true, force: true });
    } catch {}
  });
  return path.join(dir, "verdict");
}

function buildChildEnv(seed, parsed, ctx) {
  let env = process.env;
  const dropped = [VERDICT_ENV, ...BPS_SEED_ENV];
  if (Object.keys(env).some((k) => dropped.includes(k.toUpperCase()))) {
    env = Object.fromEntries(Object.entries(env).filter(([k]) => !dropped.includes(k.toUpperCase())));
  }
  if (seed) env = { ...env, [BPS_SEED_ENV[0]]: seed.key, [BPS_SEED_ENV[1]]: seed.value };
  if (!parsed.requireVerdict) return { env, marker: null };
  const marker = createVerdictMarker(ctx);
  return {
    marker,
    env: { ...env, [VERDICT_ENV]: ctx.platform === "win32" ? marker.replaceAll("\\", "/") : marker },
  };
}

function attachChildLifecycle(child, parsed, ctx, marker) {
  const forward = (signal) => {
    if (!child.killed) child.kill(signal);
  };
  process.on("SIGTERM", () => forward("SIGTERM"));
  process.on("SIGINT", () => forward("SIGINT"));
  child.on("error", (err) => childFailure(parsed, ctx, "spawn", err.message));
  child.on("exit", (code, signal) => {
    const killedBy = signal ?? msysSignal(code, ctx.platform, parsed.failClosed);
    if (killedBy) childFailure(parsed, ctx, "signal", killedBy);
    if (parsed.failClosed && code !== 0 && code !== 2) childFailure(parsed, ctx, "code", `exit ${code}`);
    if (marker !== null && code === 0 && !existsSync(marker)) fail(failureLine("no-verdict", ctx), 2);
    process.exit(code ?? 1);
  });
}

async function main() {
  const parsed = parseLaunchArgs(process.argv.slice(2));
  if (parsed.error) fail(failureLine("usage", { detail: parsed.error }));
  const gateCtx = { script: parsed.script };
  const gates = bpsSeedPlatform(process.platform) ? parsed.gates : parsed.gates.filter((gate) => gate.flag !== "--bps-seed");
  if (!optionGateOpen(parsed.gates, process.env, gateCtx)) process.exit(0);
  const { input, seed, holdOpen } = await readAndGateStdin(gates, gateCtx);
  const { platform } = process;
  const bash = resolveBash(process.env, platform, isFile);
  const ctx = { script: parsed.script, bash, platform };
  if (!bash) fail(failureLine("no-bash", ctx));
  const { env, marker } = buildChildEnv(seed, parsed, ctx);
  const child = spawn(bash, [parsed.script, ...parsed.args], {
    stdio: input !== null ? ["pipe", "inherit", "inherit"] : "inherit",
    env,
    windowsHide: true,
    shell: false,
  });
  if (input !== null) {
    child.stdin.on("error", () => {});
    if (holdOpen) child.stdin.write(input);
    else child.stdin.end(input);
  }
  attachChildLifecycle(child, parsed, ctx, marker);
}

function realPath(p) {
  try {
    return realpathSync(p);
  } catch {
    return path.resolve(p);
  }
}

function invokedDirectly() {
  const arg = process.argv[1];
  if (!arg) return false;
  return realPath(arg) === realPath(fileURLToPath(import.meta.url));
}

if (invokedDirectly()) main();
