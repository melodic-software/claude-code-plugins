#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));
import { spawnSync } from "node:child_process";
import { lstatSync, readFileSync, realpathSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve as resolvePath } from "node:path";
import { fileURLToPath } from "node:url";
const { readLayers } = await import(_pluginUrl("lib/config-cascade.mjs").href);
const { resolveConventionHome } = await import(_pluginUrl("lib/hook-enabled.mjs").href);

const here = dirname(fileURLToPath(import.meta.url));
const schema = JSON.parse(readFileSync(_pluginPath("schemas/improvement.schema.json"), "utf8"));

export const DEFAULT_WINDOW = "90 days ago";
export const DEFAULT_TOP = 50;
export const WINDOW_RE = /^[A-Za-z0-9 .:,/+-]+$/;
export const DEFAULT_BOT_AUTHOR_PATTERNS = [
  "\\[bot\\]$",
  "noreply",
  "renovate",
  "dependabot",
  "github-actions",
];

const POSIX_CLASSES = {
  alnum: "A-Za-z0-9",
  alpha: "A-Za-z",
  ascii: "\\x00-\\x7f",
  blank: " \\t",
  cntrl: "\\x00-\\x1f\\x7f",
  digit: "0-9",
  graph: "!-~",
  lower: "a-z",
  print: " -~",
  punct: "!\"#$%&'()*+,\\-./:;<=>?@[\\\\\\]^_`{|}~",
  space: " \\t\\r\\n\\v\\f",
  upper: "A-Z",
  word: "A-Za-z0-9_",
  xdigit: "0-9A-Fa-f",
};
const ESCAPES = { a: 7, b: 8, t: 9, n: 10, v: 11, f: 12, r: 13, '"': 34, "\\": 92 };
const ATTR_BATCH_SIZE = 200;
const MIN_SPAN_DAYS = 7;
const MIN_SPAN_COMMITS = 5;

const cmp = (x, y) => (x < y ? -1 : x > y ? 1 : 0);

export function translatePosixEre(pattern) {
  let out = "";
  let inClass = false;
  for (let i = 0; i < pattern.length; ) {
    const ch = pattern[i];
    if (!inClass) {
      if (ch === "\\" && i + 1 < pattern.length) {
        out += pattern.slice(i, i + 2);
        i += 2;
      } else if (ch === "[") {
        inClass = true;
        out += "[";
        i += 1;
        if (i < pattern.length && pattern[i] === "^") {
          out += "^";
          i += 1;
        }
        if (i < pattern.length && pattern[i] === "]") {
          out += "\\]";
          i += 1;
        }
      } else {
        out += ch;
        i += 1;
      }
    } else if (ch === "[" && i + 1 < pattern.length && (pattern[i + 1] === ":" || pattern[i + 1] === "." || pattern[i + 1] === "=")) {
      const marker = pattern[i + 1];
      const closeIdx = pattern.indexOf(`${marker}]`, i + 2);
      if (closeIdx !== -1) {
        if (marker === ":") {
          const cls = pattern.slice(i + 2, closeIdx);
          if (!Object.hasOwn(POSIX_CLASSES, cls)) {
            throw new SyntaxError(`unsupported POSIX character class [:${cls}:]`);
          }
          out += POSIX_CLASSES[cls];
          i = closeIdx + 2;
          continue;
        }
        throw new SyntaxError(`unsupported POSIX bracket expression [${marker}...${marker}]`);
      }
      out += ch;
      i += 1;
    } else if (ch === "\\" && i + 1 < pattern.length) {
      out += pattern.slice(i, i + 2);
      i += 2;
    } else if (ch === "]") {
      inClass = false;
      out += "]";
      i += 1;
    } else {
      out += ch;
      i += 1;
    }
  }
  return out;
}

export function compileEre(pattern) {
  return new RegExp(translatePosixEre(pattern));
}

function usage() {
  return [
    "Usage: node hotspots.mjs [options]",
    "",
    "Read-only Stage 1 git churn x indentation-complexity hotspot analyzer.",
    "",
    "Options:",
    "  --repo <path>              Target repository path (default: .)",
    "  --home <dir>               Override convention home (default: from AGENTS.md/CLAUDE.md or docs/conventions)",
    `  --since <window>           Override change-frequency window (default: "${DEFAULT_WINDOW}")`,
    "  --user-config <json>       Pass plugin userConfig object below team/personal YAML layers",
    "  --json                     Emit structured JSON report on stdout",
    "  --exclude <ere>            Exclude matching repo-relative paths (POSIX ERE, repeatable)",
    "  --no-exclude-defaults      Disable .gitattributes mechanical exclusions",
    "  --exclude-defaults         Enable .gitattributes mechanical exclusions",
    "  --exclude-author <pattern> Exclude commits whose author name matches case-insensitive regex (repeatable)",
    "  --all-authors              Disable default bot-author exclusions",
    "  --no-config                Skip reading improvement.yaml / improvement.local.yaml",
    "  --no-renames               Pass --no-renames to git log",
    `  --top <n>                  Surviving top-churn files fed into median/quadrant ranking (default: ${DEFAULT_TOP})`,
    "  --help, -h                 Print this help",
  ].join("\n");
}

class CliError extends Error {
  constructor(message) {
    super(message);
    this.name = "CliError";
  }
}

export function validateWindow(raw) {
  if (typeof raw !== "string") return false;
  const trimmed = raw.trim();
  if (trimmed === "" || trimmed.startsWith("-")) return false;
  return WINDOW_RE.test(trimmed);
}

export function parseArgs(argv) {
  const opts = {
    repo: ".",
    home: null,
    since: null,
    userConfig: null,
    excludeDefaults: null,
    json: false,
    excludes: [],
    excludeAuthors: [],
    allAuthors: false,
    config: true,
    noRenames: false,
    top: DEFAULT_TOP,
    help: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const flag = argv[i];
    const value = () => {
      if (i + 1 >= argv.length) throw new CliError(`${flag} needs a value`);
      i += 1;
      return argv[i];
    };
    if (flag === "--help" || flag === "-h") opts.help = true;
    else if (flag === "--repo") opts.repo = value();
    else if (flag === "--home") opts.home = value();
    else if (flag === "--since") {
      const raw = value();
      if (!validateWindow(raw)) {
        throw new CliError(`--since ${JSON.stringify(raw)} is malformed; expected letters, digits, spaces and .:,/+- only (and not starting with '-')`);
      }
      opts.since = raw.trim();
    } else if (flag === "--user-config") {
      const raw = value();
      let parsed;
      try {
        parsed = JSON.parse(raw);
      } catch (err) {
        throw new CliError(`--user-config must be valid JSON: ${err.message}`);
      }
      if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
        throw new CliError("--user-config must be a JSON object");
      }
      opts.userConfig = parsed;
    } else if (flag === "--no-exclude-defaults") opts.excludeDefaults = false;
    else if (flag === "--exclude-defaults") opts.excludeDefaults = true;
    else if (flag === "--json") opts.json = true;
    else if (flag === "--exclude") {
      const pattern = value();
      if (pattern === "" || /[\r\n\0]/.test(pattern)) {
        throw new CliError(`--exclude ${JSON.stringify(pattern)} must be a non-empty single-line regex`);
      }
      try {
        compileEre(pattern);
      } catch (err) {
        throw new CliError(`--exclude ${JSON.stringify(pattern)} is not a valid regex: ${err.message}`);
      }
      opts.excludes.push(pattern);
    } else if (flag === "--exclude-author") {
      const pattern = value();
      if (pattern === "" || /[\r\n\0]/.test(pattern)) {
        throw new CliError(`--exclude-author ${JSON.stringify(pattern)} must be a non-empty single-line regex`);
      }
      try {
        new RegExp(pattern, "i");
      } catch (err) {
        throw new CliError(`--exclude-author ${JSON.stringify(pattern)} is not a valid regex: ${err.message}`);
      }
      opts.excludeAuthors.push(pattern);
    } else if (flag === "--all-authors") opts.allAuthors = true;
    else if (flag === "--no-config") opts.config = false;
    else if (flag === "--no-renames") opts.noRenames = true;
    else if (flag === "--top") {
      const raw = value();
      const num = Number(raw);
      if (!/^[1-9]\d*$/.test(raw) || !Number.isSafeInteger(num)) {
        throw new CliError(`--top ${JSON.stringify(raw)} must be a positive integer`);
      }
      opts.top = num;
    } else {
      throw new CliError(`unknown argument ${JSON.stringify(flag)}`);
    }
  }
  return opts;
}

function toPosix(raw) {
  let p = String(raw ?? "").replaceAll("\\", "/");
  const m = /^([A-Za-z]):(\/.*)?$/.exec(p);
  if (m) p = `/${m[1].toLowerCase()}${m[2] ?? ""}`;
  return p.length > 1 ? p.replace(/\/+$/, "") : p;
}

function isHomeOrAncestor(root, homeDir) {
  if (!root || !homeDir) return false;
  const normRoot = toPosix(root);
  const normHome = toPosix(homeDir);
  return normRoot === normHome || `${normHome}/`.startsWith(`${normRoot}/`);
}

function readRegularFile(path) {
  try {
    const st = lstatSync(path);
    if (st.isSymbolicLink() || !st.isFile()) return null;
    return readFileSync(path, "utf8");
  } catch {
    return null;
  }
}

export { resolveConventionHome };

function runGit(root, args, options = {}) {
  const run = spawnSync("git", ["-C", root, ...args], {
    encoding: "utf8",
    maxBuffer: 256 * 1024 * 1024,
    ...options,
  });
  if (run.error) throw new CliError(`git did not run: ${run.error.message}`);
  return run;
}

function resolveGitRoot(repoArg) {
  const target = resolvePath(repoArg);
  let st;
  try {
    st = statSync(target);
  } catch {
    throw new CliError(`--repo ${JSON.stringify(repoArg)} does not exist`);
  }
  if (!st.isDirectory()) throw new CliError(`--repo ${JSON.stringify(repoArg)} is not a directory`);
  const run = runGit(target, ["rev-parse", "--show-toplevel"]);
  if (run.status !== 0) {
    throw new CliError(`--repo ${JSON.stringify(repoArg)} is not inside a git working tree: ${run.stderr.trim()}`);
  }
  return realpathSync(run.stdout.trim());
}

/** Decode a path git printed C-quoted (holding `"`, `\` or a control char). */
function unquoteGitPath(line) {
  if (line.length < 2 || !line.startsWith('"') || !line.endsWith('"')) return line;
  const bytes = [];
  const body = line.slice(1, -1);
  for (let i = 0; i < body.length; i += 1) {
    if (body[i] !== "\\") {
      bytes.push(...Buffer.from(body[i], "utf8"));
    } else if (/^[0-7]{3}$/.test(body.slice(i + 1, i + 4))) {
      bytes.push(parseInt(body.slice(i + 1, i + 4), 8));
      i += 3;
    } else {
      bytes.push(ESCAPES[body[i + 1]] ?? body.charCodeAt(i + 1));
      i += 1;
    }
  }
  return Buffer.from(bytes).toString("utf8");
}

/**
 * Parse a safe `--since` window string into a UTC epoch-seconds cutoff relative to `nowMs`,
 * or null when git accepts a format JS cannot deterministically convert to a cutoff timestamp.
 */
export function parseWindowCutoff(windowStr, nowMs = Date.now()) {
  const trimmed = windowStr.trim();
  const rel = /^(\d+)\s+(day|days|week|weeks|month|months|year|years)\s+ago$/i.exec(trimmed);
  if (rel) {
    const n = Number(rel[1]);
    const unit = rel[2].toLowerCase();
    const d = new Date(nowMs);
    if (unit.startsWith("day")) d.setUTCDate(d.getUTCDate() - n);
    else if (unit.startsWith("week")) d.setUTCDate(d.getUTCDate() - n * 7);
    else if (unit.startsWith("month")) d.setUTCMonth(d.getUTCMonth() - n);
    else if (unit.startsWith("year")) d.setUTCFullYear(d.getUTCFullYear() - n);
    return Math.floor(d.getTime() / 1000);
  }
  if (/^\d{4}-\d{2}-\d{2}(?:[T ][\d:.+-Z]+)?$/.test(trimmed)) {
    const iso = trimmed.length === 10 ? `${trimmed}T00:00:00Z` : trimmed;
    const ms = Date.parse(iso);
    if (!Number.isNaN(ms)) return Math.floor(ms / 1000);
  }
  return null;
}

export function resolveWindowCutoff(root, windowStr, nowMs) {
  if (nowMs !== undefined) return parseWindowCutoff(windowStr, nowMs);
  const run = runGit(root, ["rev-parse", `--since=${windowStr}`]);
  if (run.status === 0) {
    const match = /--max-age=(-?\d+)/.exec(run.stdout.trim());
    if (match) return Number(match[1]);
  }
  return parseWindowCutoff(windowStr, Date.now());
}

function loadConfig(opts, root, userHome) {
  const result = {
    churn_window: DEFAULT_WINDOW,
    churn_exclude: [],
    churn_exclude_defaults: true,
    home: opts.home ?? "docs/conventions",
    errors: [],
    gaps: [],
  };

  const excludeSeen = new Set();
  const addExclude = (pattern, source) => {
    if (typeof pattern !== "string" || pattern === "" || /[\r\n\0]/.test(pattern)) {
      result.errors.push(`${source}: churn_exclude entry ${JSON.stringify(pattern)} is malformed and skipped`);
      return;
    }
    try {
      compileEre(pattern);
    } catch (err) {
      result.errors.push(`${source}: churn_exclude entry ${JSON.stringify(pattern)} is not a valid regex (${err.message}) and skipped`);
      return;
    }
    if (!excludeSeen.has(pattern)) {
      excludeSeen.add(pattern);
      result.churn_exclude.push(pattern);
    }
  };

  let userConfigScalars;
  let userExcludes = [];
  if (opts.userConfig !== null) {
    userConfigScalars = {};
    for (const [k, v] of Object.entries(opts.userConfig)) {
      if (k === "churn_exclude") {
        if (v === undefined || v === null || v === "" || (typeof v === "string" && v.startsWith("${user_config."))) continue;
        if (Array.isArray(v)) userExcludes = v;
        else result.errors.push(`userConfig: churn_exclude expected an array of regex strings, got ${JSON.stringify(v)}`);
      } else {
        userConfigScalars[k] = v;
      }
    }
  }

  let projectRootForLayers = opts.config ? root : null;
  let home = opts.home;
  if (opts.config && isHomeOrAncestor(root, userHome)) {
    result.gaps.push("gap: config -- repository root is $HOME or an ancestor; skipped repository team/local config layers");
    projectRootForLayers = null;
  } else if (opts.config && home === null) {
    const resolved = resolveConventionHome(root);
    if (resolved === null) {
      projectRootForLayers = null;
      result.home = null;
    } else {
      home = resolved;
      result.home = home;
    }
  } else if (home !== null) {
    result.home = home;
  }

  if (projectRootForLayers !== null || userConfigScalars !== undefined) {
    const { layers } = readLayers({
      plugin: "improvement",
      projectRoot: projectRootForLayers,
      home: home ?? "docs/conventions",
      schema,
      userConfig: userConfigScalars,
      userHome,
    });

    for (const pat of userExcludes) addExclude(pat, "userConfig");

    for (const layer of layers) {
      for (let i = 0; i < layer.errors.length; i += 1) {
        const key = layer.error_keys[i];
        if (
          key === null ||
          key === "churn_window" ||
          key === "churn_exclude" ||
          key === "churn_exclude_defaults" ||
          key.startsWith("churn_exclude.")
        ) {
          result.errors.push(layer.errors[i]);
        }
      }
      const vals = layer.values ?? {};
      if (Object.hasOwn(vals, "churn_window")) {
        if (validateWindow(vals.churn_window)) {
          result.churn_window = vals.churn_window.trim();
        } else {
          result.errors.push(`${layer.name}${layer.path ? ` (${layer.path})` : ""}: churn_window ${JSON.stringify(vals.churn_window)} is malformed and ignored`);
        }
      }
      if (Object.hasOwn(vals, "churn_exclude_defaults") && typeof vals.churn_exclude_defaults === "boolean") {
        result.churn_exclude_defaults = vals.churn_exclude_defaults;
      }
      if (Object.hasOwn(vals, "churn_exclude") && Array.isArray(vals.churn_exclude)) {
        const source = `${layer.name}${layer.path ? ` (${layer.path})` : ""}`;
        for (const pat of vals.churn_exclude) addExclude(pat, source);
      }
    }
  }

  for (const pat of opts.excludes) addExclude(pat, "argument");
  if (opts.excludeDefaults !== null) result.churn_exclude_defaults = opts.excludeDefaults;
  if (opts.since !== null) result.churn_window = opts.since;
  return result;
}

/**
 * Compute indentation-based complexity proxy and non-blank LOC:
 * tabs expanded to 4 spaces, blank lines skipped, leading spaces divided by 4 (floored).
 */
export function computeIndent(text) {
  let indent = 0;
  let loc = 0;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.includes("\t") ? raw.replaceAll("\t", "    ") : raw;
    let spaces = 0;
    while (spaces < line.length && line.charCodeAt(spaces) === 32) spaces += 1;
    if (spaces === line.length) continue;
    indent += Math.floor(spaces / 4);
    loc += 1;
  }
  return { indent, loc };
}

function readFileMetrics(root, relPath) {
  const full = join(root, relPath);
  let st;
  try {
    st = lstatSync(full);
  } catch {
    return null;
  }
  if (!st.isFile()) return null;
  const buf = readFileSync(full);
  const probeLen = Math.min(buf.length, 8192);
  for (let i = 0; i < probeLen; i += 1) {
    if (buf[i] === 0) return { binary: true };
  }
  return { binary: false, ...computeIndent(buf.toString("utf8")) };
}

export function lowerMedian(values) {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor((sorted.length - 1) / 2)];
}

export function quadrantOf(commits, indent, medianChurn, medianIndent) {
  const highChurn = commits > medianChurn;
  const highIndent = indent > medianIndent;
  if (highChurn && highIndent) return "high-churn-high-complexity";
  if (highChurn && !highIndent) return "high-churn-low-complexity";
  if (!highChurn && highIndent) return "low-churn-high-complexity";
  return "low-churn-low-complexity";
}

export function classifyHotspots(metricsRows) {
  if (metricsRows.length === 0) {
    return { median_churn: null, median_indent: null, hotspots: [], rows: [] };
  }
  const median_churn = lowerMedian(metricsRows.map((r) => r.commits));
  const median_indent = lowerMedian(metricsRows.map((r) => r.indent));
  const rows = metricsRows
    .map((r) => ({
      path: r.path,
      commits: r.commits,
      loc: r.loc,
      indent: r.indent,
      quadrant: quadrantOf(r.commits, r.indent, median_churn, median_indent),
    }))
    .sort((a, b) => b.commits * b.indent - a.commits * a.indent || b.commits - a.commits || cmp(a.path, b.path));
  const hotspots = rows.filter((r) => r.quadrant === "high-churn-high-complexity");
  return { median_churn, median_indent, hotspots, rows };
}

function checkGitAttributes(root, paths) {
  const excluded = new Set();
  if (paths.length === 0) return excluded;
  const run = runGit(root, ["check-attr", "--stdin", "-z", "linguist-generated", "linguist-vendored", "export-ignore"], {
    input: `${paths.join("\0")}\0`,
  });
  if (run.status !== 0) return excluded;
  const parts = run.stdout.split("\0");
  for (let i = 0; i + 2 < parts.length; i += 3) {
    const file = parts[i];
    const value = parts[i + 2];
    if (value === "set" || value === "true") excluded.add(file);
  }
  return excluded;
}

function repoHasMechanicalGitAttributes(root) {
  const run = runGit(root, ["ls-files", "-z", "--", ".gitattributes", "**/.gitattributes"]);
  if (run.status !== 0) return false;
  const files = run.stdout.split("\0").filter(Boolean);
  for (const rel of files) {
    const text = readRegularFile(join(root, rel));
    if (text && /(?:^|\s)(?:linguist-generated|linguist-vendored|export-ignore)(?:=true|\s|$)/m.test(text)) {
      return true;
    }
  }
  return false;
}

export function runHotspots(opts, { nowMs, userHome = homedir() } = {}) {
  const root = resolveGitRoot(opts.repo);
  const cfg = loadConfig(opts, root, userHome);
  const gaps = [...cfg.gaps];
  for (const err of cfg.errors) gaps.push(`gap: config -- ${err}`);

  const shallowRun = runGit(root, ["rev-parse", "--is-shallow-repository"]);
  const shallow = shallowRun.status === 0 && shallowRun.stdout.trim() === "true";
  if (shallow) {
    gaps.push("gap: churn -- shallow clone; history truncated, rankings would be wrong (unshallow the clone so future runs can rank on churn)");
    return {
      status: "gap",
      window: cfg.churn_window,
      requested_window: cfg.churn_window,
      window_clamped: false,
      shallow: true,
      oldest_commit_date: null,
      median_churn: null,
      median_indent: null,
      hotspots: [],
      rows: [],
      gaps,
    };
  }

  const rootsRun = runGit(root, ["rev-list", "--max-parents=0", "HEAD"]);
  if (rootsRun.status !== 0 || rootsRun.stdout.trim() === "") {
    gaps.push("gap: churn -- repository has no commits");
    return {
      status: "gap",
      window: cfg.churn_window,
      requested_window: cfg.churn_window,
      window_clamped: false,
      shallow: false,
      oldest_commit_date: null,
      median_churn: null,
      median_indent: null,
      hotspots: [],
      rows: [],
      gaps,
    };
  }

  const rootShas = rootsRun.stdout.trim().split(/\s+/).filter(Boolean);
  const showRun = runGit(root, ["show", "-s", "--format=%ct%x1f%cs", ...rootShas]);
  let oldestEpoch = Infinity;
  let oldestDate = null;
  for (const line of showRun.stdout.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    const [ctStr, cs] = trimmed.split("\x1f");
    const ct = Number(ctStr);
    if (Number.isFinite(ct) && ct < oldestEpoch) {
      oldestEpoch = ct;
      oldestDate = cs;
    }
  }

  const cutoffEpoch = resolveWindowCutoff(root, cfg.churn_window, nowMs);
  const nowEpoch = Math.floor((nowMs ?? Date.now()) / 1000);
  let effectiveWindow = cfg.churn_window;
  let windowClamped = false;
  let useSinceArg = true;

  if (cutoffEpoch === null) {
    gaps.push(
      `gap: churn -- could not convert requested window '${cfg.churn_window}' to a cutoff timestamp to verify history depth`,
    );
    return {
      status: "gap",
      window: cfg.churn_window,
      requested_window: cfg.churn_window,
      window_clamped: false,
      shallow: false,
      oldest_commit_date: oldestDate,
      median_churn: null,
      median_indent: null,
      hotspots: [],
      rows: [],
      gaps,
    };
  }

  if (Number.isFinite(oldestEpoch) && oldestEpoch > cutoffEpoch) {
    const spanDays = Math.max(0, Math.floor((nowEpoch - oldestEpoch) / 86400));
    const countRun = runGit(root, ["rev-list", "--count", "HEAD"]);
    const totalCommits = countRun.status === 0 ? Number(countRun.stdout.trim()) : 0;
    windowClamped = true;
    effectiveWindow = `${spanDays}d`;
    if (spanDays < MIN_SPAN_DAYS && totalCommits < MIN_SPAN_COMMITS) {
      gaps.push(
        `gap: churn -- history span (${spanDays}d, ${totalCommits} commits since ${oldestDate}) is shorter than requested '${cfg.churn_window}' and too short for meaningful churn rankings`,
      );
      return {
        status: "gap",
        window: effectiveWindow,
        requested_window: cfg.churn_window,
        window_clamped: true,
        shallow: false,
        oldest_commit_date: oldestDate,
        median_churn: null,
        median_indent: null,
        hotspots: [],
        rows: [],
        gaps,
      };
    }
    gaps.push(
      `gap: churn window clamped -- requested '${cfg.churn_window}' predates oldest commit ${oldestDate}; clamped to ${effectiveWindow}`,
    );
    useSinceArg = false;
  }

  const authorPatterns = [
    ...(opts.allAuthors ? [] : DEFAULT_BOT_AUTHOR_PATTERNS),
    ...opts.excludeAuthors,
  ];
  const authorRegexes = authorPatterns.map((p) => new RegExp(p, "i"));
  const excludeRegexes = cfg.churn_exclude.map((p) => compileEre(p));

  const logArgs = [
    "-c",
    "core.quotepath=off",
    "-c",
    "log.showSignature=false",
    "log",
    "--no-color",
    "--format=%x1e%an",
    "--name-only",
  ];
  if (opts.noRenames) logArgs.push("--no-renames");
  if (useSinceArg) logArgs.push(`--since=${cfg.churn_window}`);

  const logRun = runGit(root, logArgs);
  if (logRun.status !== 0) {
    throw new CliError(`git log failed: ${logRun.stderr.trim()}`);
  }

  const churnByPath = new Map();
  let commitsRead = 0;
  let commitsExcludedByAuthor = 0;
  for (const record of logRun.stdout.split("\x1e").slice(1)) {
    commitsRead += 1;
    const lines = record.split("\n");
    const author = lines[0] ?? "";
    if (authorRegexes.some((re) => re.test(author))) {
      commitsExcludedByAuthor += 1;
      continue;
    }
    const seenInCommit = new Set();
    for (let i = 1; i < lines.length; i += 1) {
      const rawLine = lines[i];
      if (!rawLine) continue;
      const file = unquoteGitPath(rawLine);
      if (!file || seenInCommit.has(file)) continue;
      seenInCommit.add(file);
      churnByPath.set(file, (churnByPath.get(file) ?? 0) + 1);
    }
  }

  const sortedCandidates = [...churnByPath.entries()]
    .filter(([file]) => !excludeRegexes.some((re) => re.test(file)))
    .sort((a, b) => b[1] - a[1] || cmp(a[0], b[0]));

  const surviving = [];
  let excludedByGitAttributes = 0;
  let binarySkipped = 0;
  let offset = 0;

  while (surviving.length < opts.top && offset < sortedCandidates.length) {
    const batch = sortedCandidates.slice(offset, offset + ATTR_BATCH_SIZE);
    offset += batch.length;
    const attrExcluded = cfg.churn_exclude_defaults
      ? checkGitAttributes(root, batch.map(([file]) => file))
      : new Set();

    for (const [file, commits] of batch) {
      if (surviving.length >= opts.top) break;
      if (attrExcluded.has(file)) {
        excludedByGitAttributes += 1;
        continue;
      }
      const metrics = readFileMetrics(root, file);
      if (metrics === null) continue;
      if (metrics.binary) {
        binarySkipped += 1;
        continue;
      }
      surviving.push({ path: file, commits, indent: metrics.indent, loc: metrics.loc });
    }
  }

  if (cfg.churn_exclude_defaults && excludedByGitAttributes === 0 && !repoHasMechanicalGitAttributes(root)) {
    const homeLabel = cfg.home ? `${cfg.home}/improvement.yaml` : "improvement.yaml";
    gaps.push(
      `gap: churn exclusions -- no mechanical files resolved from repository .gitattributes; declare churn_exclude in ${homeLabel} or run /improvement:setup apply`,
    );
  }

  if (surviving.length === 0) {
    gaps.push("gap: churn -- no surviving text files in window after exclusions");
    return {
      status: "gap",
      window: effectiveWindow,
      requested_window: cfg.churn_window,
      window_clamped: windowClamped,
      shallow: false,
      oldest_commit_date: oldestDate,
      commits_read: commitsRead,
      commits_excluded_author: commitsExcludedByAuthor,
      excluded_by_gitattributes: excludedByGitAttributes,
      binary_skipped: binarySkipped,
      median_churn: null,
      median_indent: null,
      hotspots: [],
      rows: [],
      gaps,
    };
  }

  const classified = classifyHotspots(surviving);
  return {
    status: "ok",
    window: effectiveWindow,
    requested_window: cfg.churn_window,
    window_clamped: windowClamped,
    shallow: false,
    oldest_commit_date: oldestDate,
    commits_read: commitsRead,
    commits_excluded_author: commitsExcludedByAuthor,
    excluded_by_gitattributes: excludedByGitAttributes,
    binary_skipped: binarySkipped,
    surviving_files: surviving.length,
    median_churn: classified.median_churn,
    median_indent: classified.median_indent,
    hotspots: classified.hotspots,
    rows: classified.rows,
    gaps,
  };
}

function formatText(report) {
  const lines = [];
  lines.push(
    `status: ${report.status} | window: ${report.window}${report.window_clamped ? " (clamped)" : ""} | shallow: ${report.shallow}`,
  );
  if (report.status === "ok") {
    lines.push(
      `medians: churn=${report.median_churn}, indent=${report.median_indent} (top ${report.surviving_files} surviving files, ${report.commits_read - report.commits_excluded_author}/${report.commits_read} commits kept)`,
    );
    if (report.hotspots.length === 0) {
      lines.push("hotspots: none in high-churn x high-complexity quadrant");
    } else {
      lines.push("hotspots (high-churn x high-complexity, ranked by commits x indent):");
      for (const h of report.hotspots) {
        lines.push(`  ${h.path}  hotspot: ${h.commits} commits/${report.window} x indent ${h.indent} (${h.loc} LOC) - rung 2`);
      }
    }
  }
  for (const gap of report.gaps) lines.push(gap);
  return `${lines.join("\n")}\n`;
}

function isDirectRun() {
  if (!process.argv[1]) return false;
  const selfPath = fileURLToPath(import.meta.url);
  try {
    return realpathSync(process.argv[1]) === realpathSync(selfPath);
  } catch {
    return resolvePath(process.argv[1]) === selfPath;
  }
}

if (isDirectRun()) {
  try {
    const opts = parseArgs(process.argv.slice(2));
    if (opts.help) {
      process.stdout.write(`${usage()}\n`);
      process.exit(0);
    }
    const report = runHotspots(opts);
    if (opts.json) process.stdout.write(`${JSON.stringify(report, null, 2)}\n`);
    else process.stdout.write(formatText(report));
  } catch (err) {
    if (err instanceof CliError) {
      process.stderr.write(`hotspots: ${err.message}\n`);
      process.exit(2);
    }
    throw err;
  }
}
