#!/usr/bin/env node
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { closeSync, constants, existsSync, fstatSync, mkdirSync, openSync, readdirSync, readFileSync, readlinkSync, realpathSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

const DATA_PLACEHOLDER = "${CLAUDE_PLUGIN_DATA}";
export const DEFAULT_TTL_MS = 2 * 60 * 60 * 1000;
const WRITE_TOOLS = new Set(["Write", "Edit", "NotebookEdit", "MultiEdit"]);
const SHELL_TOOLS = new Set(["Bash", "PowerShell"]);

const MUTATING_GIT_SUBCOMMANDS = new Set([
  "add",
  "am",
  "apply",
  "checkout",
  "cherry-pick",
  "clean",
  "commit",
  "merge",
  "mv",
  "pull",
  "push",
  "rebase",
  "reset",
  "restore",
  "revert",
  "rm",
  "stash",
  "switch",
]);

const MUTATING_SHELL_PATTERNS = [
  /(?:^|[;&|]\s*|\s)(?:tee|mv|cp|rm|rmdir|mkdir|touch|chmod|chown|ln|dd|truncate|install|patch)(?:\s|$)/,
  /\bsed\b[^\n;&|]*\s-i(?:\b|=)/,
  /\bperl\b[^\n;&|]*\s-[a-zA-Z]*i/,
  /\bfind\b[^\n;&|]*\s(?:-delete|-exec\b|-execdir\b)/,
  /\b(?:python3?|node|ruby|perl)\b[^\n;&|]*\s-(?:c|e)\b/,
  /\b(?:bash|sh|zsh|pwsh|powershell)\b[^\n;&|]*\s-(?:c|Command)\b/i,
  /\b(?:Set-Content|Add-Content|Out-File|New-Item|Remove-Item|Move-Item|Copy-Item|Rename-Item|Clear-Content|Set-ItemProperty)\b/i,
  /\bsweep-audit-guard(?:\.mjs)?\b/,
];

export function normalizeCwd(dir) {
  const resolved = path.resolve(dir);
  try {
    return realpathSync(resolved);
  } catch {
    return resolved;
  }
}

function isUsablePath(value) {
  return typeof value === "string" && value.length > 0 && value !== DATA_PLACEHOLDER && !value.includes("${");
}

export function markerDir(env = process.env, override = "", dataDir = "") {
  if (isUsablePath(override)) return path.resolve(override);
  if (isUsablePath(dataDir)) {
    return path.join(path.resolve(dataDir), "sweep-all-audit");
  }
  const data = env.CLAUDE_PLUGIN_DATA ?? "";
  if (isUsablePath(data)) {
    return path.join(path.resolve(data), "sweep-all-audit");
  }
  if (isUsablePath(env.XDG_STATE_HOME)) {
    return path.join(path.resolve(env.XDG_STATE_HOME), "discipline", "sweep-all-audit");
  }
  if (isUsablePath(env.XDG_CACHE_HOME)) {
    return path.join(path.resolve(env.XDG_CACHE_HOME), "discipline", "sweep-all-audit");
  }
  if (isUsablePath(env.LOCALAPPDATA)) {
    return path.join(path.resolve(env.LOCALAPPDATA), "discipline", "sweep-all-audit");
  }
  const home = env.HOME || env.USERPROFILE || homedir();
  return path.join(path.resolve(home), ".cache", "discipline", "sweep-all-audit");
}

export function markerPathForCwd(dir, cwd) {
  const realCwd = normalizeCwd(cwd);
  const hash = createHash("sha256").update(realCwd).digest("hex").slice(0, 16);
  return path.join(dir, `${hash}.json`);
}

export function isWithinDir(candidate, root) {
  if (!candidate || !root) return false;
  const rel = path.relative(normalizeCwd(root), normalizeCwd(candidate));
  return rel === "" || (!rel.startsWith("..") && !path.isAbsolute(rel));
}

export function readLiveMarkers(dir, now = Date.now()) {
  if (!existsSync(dir)) return [];
  let entries;
  try {
    entries = readdirSync(dir);
  } catch {
    return [];
  }
  const live = [];
  for (const name of entries) {
    if (!name.endsWith(".json")) continue;
    const full = path.join(dir, name);
    try {
      const parsed = JSON.parse(readFileSync(full, "utf8"));
      const armedAt = Number(parsed?.armedAt ?? 0);
      const ttlMs = Number(parsed?.ttlMs ?? DEFAULT_TTL_MS);
      if (typeof parsed?.realCwd === "string" && armedAt > 0 && armedAt + ttlMs >= now) {
        live.push({ ...parsed, file: full });
      }
    } catch {
      live.push({ realCwd: "*", armedAt: now, ttlMs: DEFAULT_TTL_MS, file: full, corrupt: true });
    }
  }
  return live;
}

function hashUntrackedFiles(hasher, repoRoot) {
  let raw = "";
  try {
    raw = execFileSync("git", ["-C", repoRoot, "ls-files", "--others", "--exclude-standard", "-z"], {
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
      maxBuffer: 16 * 1024 * 1024,
    });
  } catch {
    return;
  }
  const relPaths = raw.split("\0").filter(Boolean).sort();
  for (const rel of relPaths) {
    const full = path.join(repoRoot, rel);
    try {
      const target = readlinkSync(full);
      hasher.update("L\0").update(rel).update("\0").update(target).update("\0");
      continue;
    } catch (err) {
      if (err?.code !== "EINVAL") {
        hasher.update("M\0").update(rel).update("\0");
        continue;
      }
    }
    let fd = -1;
    try {
      fd = openSync(full, constants.O_RDONLY | (constants.O_NOFOLLOW ?? 0));
      const st = fstatSync(fd);
      if (st.isFile()) {
        hasher.update("F\0").update(rel).update("\0").update(readFileSync(fd)).update("\0");
      } else {
        hasher.update("X\0").update(rel).update("\0");
      }
    } catch {
      hasher.update("M\0").update(rel).update("\0");
    } finally {
      if (fd >= 0) closeSync(fd);
    }
  }
}

export function captureTreeDigest(cwd) {
  const realCwd = normalizeCwd(cwd);
  const runGit = (args) => {
    try {
      return execFileSync("git", ["-C", realCwd, ...args], {
        encoding: "utf8",
        stdio: ["ignore", "pipe", "ignore"],
        maxBuffer: 16 * 1024 * 1024,
      });
    } catch {
      return null;
    }
  };
  const status = runGit(["status", "--porcelain=v1", "-uall"]);
  if (status === null) return { git: false, sha256: null, status: "" };
  const unstaged = runGit(["diff", "--no-ext-diff"]) ?? "";
  const staged = runGit(["diff", "--cached", "--no-ext-diff"]) ?? "";
  const head = (runGit(["rev-parse", "HEAD"]) ?? "").trim();
  const topLevel = (runGit(["rev-parse", "--show-toplevel"]) ?? "").trim() || realCwd;
  const hasher = createHash("sha256")
    .update(head)
    .update("\0")
    .update(status)
    .update("\0")
    .update(unstaged)
    .update("\0")
    .update(staged)
    .update("\0");
  hashUntrackedFiles(hasher, topLevel);
  const sha256 = hasher.digest("hex");
  return { git: true, head, sha256, status };
}

export function armAuditGuard(cwd, dir, now = Date.now()) {
  const realCwd = normalizeCwd(cwd);
  mkdirSync(dir, { recursive: true, mode: 0o700 });
  const file = markerPathForCwd(dir, realCwd);
  const tree = captureTreeDigest(realCwd);
  const record = { version: 1, cwd: path.resolve(cwd), realCwd, armedAt: now, ttlMs: DEFAULT_TTL_MS, tree };
  writeFileSync(file, `${JSON.stringify(record, null, 2)}\n`, { encoding: "utf8", mode: 0o600 });
  return { file, record };
}

export function disarmAuditGuard(cwd, dir) {
  const file = markerPathForCwd(dir, cwd);
  rmSync(file, { force: true });
  return { file };
}

export function verifyAndDisarmAuditGuard(cwd, dir) {
  const realCwd = normalizeCwd(cwd);
  const file = markerPathForCwd(dir, realCwd);
  let prior = null;
  if (existsSync(file)) {
    try {
      prior = JSON.parse(readFileSync(file, "utf8"));
    } catch {
      prior = null;
    }
  }
  rmSync(file, { force: true });
  if (!prior?.tree) return { ok: false, reason: "no armed sweep-all baseline found" };
  if (!prior.tree.git) return { ok: true, reason: "non-git directory; guard disarmed" };
  const after = captureTreeDigest(realCwd);
  if (after.sha256 === prior.tree.sha256) {
    return { ok: true, head: after.head, sha256: after.sha256 };
  }
  return {
    ok: false,
    reason: "working tree changed during audit fan-out",
    beforeSha: prior.tree.sha256,
    afterSha: after.sha256,
    beforeStatus: prior.tree.status,
    afterStatus: after.status,
  };
}

function hasUnsafeRedirection(command) {
  const scrubbed = command
    .replace(/(?:^|\s)[12]?>>?\s*\/dev\/null(?=\s|$|[;&|])/g, " ")
    .replace(/(?:^|\s)2>&1(?=\s|$|[;&|])/g, " ");
  return /(?:^|[^<])(?:[0-9]*>>?|&>>?|<>)\s*[^\s&]/.test(scrubbed);
}

function hasMutatingGit(command) {
  const matches = command.matchAll(/\bgit\b(?:\s+-[A-Za-z]\s+\S+|\s+--[a-z-]+(?:=\S+)?)*\s+([a-z][a-z-]*)/g);
  for (const m of matches) {
    const sub = m[1];
    if (MUTATING_GIT_SUBCOMMANDS.has(sub)) return sub;
    if (sub === "branch" && /\bgit\b[^\n;&|]*\bbranch\b[^\n;&|]*\s(?:-[dDmM]|--delete|--move)\b/.test(command)) {
      return "branch";
    }
    if (sub === "tag" && /\bgit\b[^\n;&|]*\btag\b[^\n;&|]*\s(?:-d|--delete|-a|-s|-f)\b/.test(command)) {
      return "tag";
    }
  }
  return null;
}

export function isMutatingShellCommand(command) {
  if (typeof command !== "string") return "non-string shell command";
  const trimmed = command.trim();
  if (!trimmed) return null;
  if (hasUnsafeRedirection(trimmed)) return "shell output redirection";
  const gitSub = hasMutatingGit(trimmed);
  if (gitSub) return `mutating git subcommand (${gitSub})`;
  for (const pat of MUTATING_SHELL_PATTERNS) {
    if (pat.test(trimmed)) return `mutating or write-capable command matching ${pat}`;
  }
  return null;
}

function targetsArmedTree(payload, markers) {
  if (markers.some((m) => m.corrupt || m.realCwd === "*")) return true;
  const cwd = typeof payload.cwd === "string" && payload.cwd ? payload.cwd : "";
  const filePath = payload.tool_input?.file_path ?? payload.tool_input?.notebook_path ?? "";
  if (!cwd && !filePath) return true;
  const resolvedTarget = filePath
    ? path.isAbsolute(filePath)
      ? filePath
      : cwd
        ? path.resolve(cwd, filePath)
        : filePath
    : "";
  return markers.some((m) => (cwd && isWithinDir(cwd, m.realCwd)) || (resolvedTarget && isWithinDir(resolvedTarget, m.realCwd)));
}

export function evaluateToolCall(payload, markers) {
  if (!markers || markers.length === 0) return null;
  if (!payload || typeof payload !== "object" || Array.isArray(payload)) {
    return "sweep-all audit write guard: malformed PreToolUse payload while audit fan-out is armed (fail-closed)";
  }
  if (typeof payload.agent_id !== "string" || payload.agent_id.length === 0) return null;
  if (!targetsArmedTree(payload, markers)) return null;
  const tool = payload.tool_name;
  if (WRITE_TOOLS.has(tool)) {
    return `sweep-all audit write guard: ${tool} is denied inside an armed sweep-all audit subagent (agent_id=${payload.agent_id}); return findings and proposed remedies in your ledger instead of writing`;
  }
  if (SHELL_TOOLS.has(tool)) {
    const why = isMutatingShellCommand(payload.tool_input?.command);
    if (why) {
      return `sweep-all audit write guard: ${tool} denied inside an armed sweep-all audit subagent (${why}); audit forks are read-only`;
    }
  }
  return null;
}

function parseCli(argv) {
  const [cmd, ...rest] = argv;
  let cwd = process.cwd();
  let dir = "";
  let dataDir = "";
  for (let i = 0; i < rest.length; i++) {
    if (rest[i] === "--cwd" && rest[i + 1]) cwd = rest[++i];
    else if (rest[i] === "--marker-dir" && rest[i + 1]) dir = rest[++i];
    else if (rest[i] === "--data-dir" && rest[i + 1]) dataDir = rest[++i];
    else return { error: `unknown argument: ${rest[i]}` };
  }
  return { cmd, cwd, dir: markerDir(process.env, dir, dataDir) };
}

function runCli(argv) {
  const opts = parseCli(argv);
  if (opts.error || !["arm", "disarm", "verify-and-disarm"].includes(opts.cmd)) {
    process.stderr.write(
      "usage: sweep-audit-guard.mjs <arm|disarm|verify-and-disarm> [--cwd <dir>] [--data-dir <dir>] [--marker-dir <dir>]\n",
    );
    process.exit(2);
  }
  if (opts.cmd === "arm") {
    const { file, record } = armAuditGuard(opts.cwd, opts.dir);
    process.stdout.write(`armed ${file} tree=${record.tree.sha256 ?? "non-git"}\n`);
    return;
  }
  if (opts.cmd === "disarm") {
    const { file } = disarmAuditGuard(opts.cwd, opts.dir);
    process.stdout.write(`disarmed ${file}\n`);
    return;
  }
  const result = verifyAndDisarmAuditGuard(opts.cwd, opts.dir);
  if (result.ok) {
    process.stdout.write(`verified-clean sha256=${result.sha256 ?? "non-git"}\n`);
    return;
  }
  process.stderr.write(`sweep-audit-guard: ${result.reason}\n`);
  if (result.afterStatus !== undefined) {
    process.stderr.write(`before:\n${result.beforeStatus}after:\n${result.afterStatus}`);
  }
  process.exit(1);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runCli(process.argv.slice(2));
}
