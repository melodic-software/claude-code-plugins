import { spawnSync } from "node:child_process";
import { existsSync, realpathSync } from "node:fs";
import process from "node:process";

export const TEAM_CONFIG_REL = "docs/conventions/guardrails.yaml";
const GIT_UNTRUSTED_ARGS = [
  "--no-pager",
  "-c",
  "core.fsmonitor=false",
  "-c",
  "core.hooksPath=/dev/null",
];

export function abbrevMatch(full, word, min) {
  if (!word.startsWith("--")) return false;
  const p = word.slice(2);
  return p.length >= min && full.startsWith(p);
}

export function isTreeWidePathspec(spec) {
  if (spec === "." || spec === ":/") return true;
  if (spec.startsWith(":(")) {
    const close = spec.indexOf(")");
    if (close > 2) {
      const magic = `,${spec.slice(2, close)},`;
      if (magic.includes(",exclude,")) return false;
      const pattern = spec.slice(close + 1);
      return pattern === "" || /^[./*?]+$/.test(pattern);
    }
  }
  if (spec.startsWith(":/")) return /^[./*?]+$/.test(spec.slice(2));
  if (spec.startsWith(":!") || spec.startsWith(":^")) return false;
  if (spec.startsWith(":")) return /^:?[./*?]*$/.test(spec.slice(1));
  return /^[./*?]+$/.test(spec);
}

export function isExcludePathspec(spec) {
  if (spec.startsWith(":!") || spec.startsWith(":^")) return true;
  if (spec.startsWith(":(")) {
    const close = spec.indexOf(")");
    if (close > 2) {
      return `,${spec.slice(2, close)},`.includes(",exclude,");
    }
  }
  return false;
}

function normalizePathForCompare(p, platform = process.platform) {
  const out = String(p ?? "").replaceAll("\\", "/");
  if (platform === "win32") {
    const m = /^\/([a-zA-Z])\/(.*)$/.exec(out) || /^([a-zA-Z]):\/(.*)$/.exec(out);
    if (m) return `${m[1].toUpperCase()}:/${m[2].toLowerCase()}`;
  }
  return out;
}

function tempRootPersists(p, env) {
  const norm = `${String(p).replace(/\/+$/, "")}/`;
  if (!norm.startsWith("/var/tmp/") && !norm.startsWith("/private/var/tmp/")) return false;
  for (const key of ["TMPDIR", "TMP", "TEMP"]) {
    const t = env[key];
    if (t && norm.startsWith(`${t.replace(/\/+$/, "")}/`)) return false;
  }
  return true;
}

function tryRealpath(p) {
  try {
    return realpathSync(p);
  } catch {
    return p;
  }
}

function isUnderTempRoot(target, env, platform) {
  const normTarget = normalizePathForCompare(target, platform);
  const candidates = [];
  const seen = new Set();
  for (const cand of [env.TMPDIR, env.TMP, env.TEMP, "/tmp", "/var/tmp"]) {
    if (!cand || seen.has(cand) || !existsSync(cand)) continue;
    seen.add(cand);
    candidates.push(cand);
  }
  for (const cand of candidates) {
    const phys = normalizePathForCompare(tryRealpath(cand), platform);
    if (phys === "/") return true;
    const base = phys.replace(/\/+$/, "");
    if (!base) continue;
    if (normTarget === base || normTarget.startsWith(`${base}/`)) return true;
  }
  return false;
}

function defaultGitRun(args, run = spawnSync) {
  return run("git", [...GIT_UNTRUSTED_ARGS, ...args], {
    encoding: "utf8",
    timeout: 5000,
    windowsHide: true,
  });
}

export function defaultReadObjectFormat(locatingOpts, run = spawnSync) {
  const res = defaultGitRun([...locatingOpts, "rev-parse", "--show-object-format"], run);
  const out = `${res.stdout ?? ""}${res.stderr ?? ""}`.trim();
  if (res.status === 0 && out === "sha1") return { width: 40, error: "" };
  if (res.status === 0 && out === "sha256") return { width: 64, error: "" };
  return { width: 0, error: out || "could not read repository object format" };
}

export function defaultReadTempScratch(locatingOpts, env, platform, run = spawnSync) {
  const res = defaultGitRun(
    [...locatingOpts, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir"],
    run,
  );
  if (res.status !== 0) return false;
  const lines = String(res.stdout ?? "")
    .replaceAll("\r", "")
    .trimEnd()
    .split("\n");
  if (lines.length !== 2 || !lines[0] || !lines[1]) return false;
  const [top, common] = lines;
  if (!isUnderTempRoot(top, env, platform) || !isUnderTempRoot(common, env, platform)) return false;
  if (tempRootPersists(top, env) || tempRootPersists(common, env)) return false;
  if (env.HOME && isUnderTempRoot(env.HOME, env, platform)) return false;
  return true;
}

const TRUE_CONFIG_VALUES = new Set(["", "true", "yes", "on", "1"]);

function readCommonDir(args, run) {
  const res = defaultGitRun(
    [...args, "rev-parse", "--path-format=absolute", "--git-common-dir"],
    run,
  );
  if (res.status !== 0) return null;
  return String(res.stdout ?? "")
    .replaceAll("\r", "")
    .replace(/\n+$/, "");
}

function readToplevelOrGitDir(locatingOpts, run) {
  for (const flag of ["--show-toplevel", "--git-dir"]) {
    const res = defaultGitRun([...locatingOpts, "rev-parse", "--path-format=absolute", flag], run);
    if (res.status === 0) {
      const val = String(res.stdout ?? "")
        .replaceAll("\r", "")
        .replace(/\n+$/, "");
      if (val) return val;
    }
  }
  return "";
}

export function defaultReadLocalSourceState(chdirOpts, sourcePath, locatingOpts, run = spawnSync, sub = "") {
  let baseOpts = chdirOpts;
  if (sub !== "clone" && !sourcePath.startsWith("/") && !/^[A-Za-z]:[\\/]/.test(sourcePath)) {
    const top = readToplevelOrGitDir(locatingOpts, run);
    if (top) baseOpts = ["-C", top];
  }
  const prefix = [...baseOpts, "-C", sourcePath];
  const srcCommon = readCommonDir(prefix, run);
  if (!srcCommon) return "";
  if (sub !== "clone" && readCommonDir(locatingOpts, run) === srcCommon) return "";
  const shallowRes = defaultGitRun([...prefix, "rev-parse", "--is-shallow-repository"], run);
  const shallow =
    shallowRes.status === 0 &&
    String(shallowRes.stdout ?? "")
      .replaceAll("\r", "")
      .replace(/\n+$/, "") === "true";
  const configRes = defaultGitRun(
    [...prefix, "config", "--local", "--get-regexp", "^(extensions\\.partialclone|remote\\..*\\.promisor)$"],
    run,
  );
  let partial = false;
  if (configRes.status === 0) {
    for (const raw of String(configRes.stdout ?? "").split("\n")) {
      const line = raw.replace(/\r$/, "");
      if (!line) continue;
      const sp = line.indexOf(" ");
      const key = sp >= 0 ? line.slice(0, sp) : line;
      const val = sp >= 0 ? line.slice(sp + 1) : "";
      if (key === "extensions.partialclone") {
        if (val) partial = true;
      } else if (TRUE_CONFIG_VALUES.has(val.toLowerCase())) {
        partial = true;
      }
    }
  }
  if (shallow && partial) return "shallow and partial";
  if (shallow) return "shallow";
  if (partial) return "partial";
  return "";
}

export function defaultReadRemoteUrl(locatingOpts, name, run = spawnSync) {
  const res = defaultGitRun([...locatingOpts, "ls-remote", "--get-url", ...(name ? ["--", name] : [])], run);
  if (res.status !== 0) return name || "";
  return String(res.stdout ?? "")
    .replaceAll("\r", "")
    .replace(/\n+$/, "");
}

export function defaultListRemotes(locatingOpts, run = spawnSync) {
  const res = defaultGitRun([...locatingOpts, "remote"], run);
  if (res.status !== 0) return [];
  return String(res.stdout ?? "")
    .split("\n")
    .map((line) => line.replace(/\r$/, ""))
    .filter(Boolean);
}

export function defaultReadRemoteGroup(locatingOpts, name, run = spawnSync) {
  if (!name) return [];
  const res = defaultGitRun([...locatingOpts, "config", "--get-all", "--", `remotes.${name}`], run);
  if (res.status !== 0) return [];
  return String(res.stdout ?? "")
    .split(/[ \t\r\n]+/)
    .filter(Boolean);
}

export function defaultReadFetchAll(locatingOpts, run = spawnSync) {
  const res = defaultGitRun([...locatingOpts, "config", "--bool", "--get", "fetch.all"], run);
  if (res.status !== 0) return false;
  return (
    String(res.stdout ?? "")
      .replaceAll("\r", "")
      .trim() === "true"
  );
}

function stripYamlCommentOutsideQuotes(raw) {
  let quote = "";
  for (let i = 0; i < raw.length; i += 1) {
    const ch = raw[i];
    if (quote === "'") {
      if (ch === "'" && raw[i + 1] === "'") {
        i += 1;
      } else if (ch === "'") {
        quote = "";
      }
      continue;
    }
    if (quote === '"') {
      if (ch === "\\" && i + 1 < raw.length) {
        i += 1;
      } else if (ch === '"') {
        quote = "";
      }
      continue;
    }
    if (ch === "'" || ch === '"') {
      quote = ch;
    } else if (ch === "#" && (i === 0 || raw[i - 1] === " " || raw[i - 1] === "\t")) {
      return raw.slice(0, i).trim();
    }
  }
  return raw.trim();
}

function parseSimpleYamlScalar(raw) {
  const cleaned = stripYamlCommentOutsideQuotes(raw.trim());
  if (!cleaned) return "";
  if (cleaned.startsWith("'") && cleaned.endsWith("'") && cleaned.length >= 2) {
    return cleaned.slice(1, -1).replaceAll("''", "'");
  }
  if (cleaned.startsWith('"') && cleaned.endsWith('"') && cleaned.length >= 2) {
    return cleaned.slice(1, -1).replace(/\\(["\\])/g, "$1");
  }
  return cleaned;
}

function parseYamlTopLevelKey(rawLine) {
  const first = rawLine[0];
  let key = "";
  let pos = 0;
  if (first === '"' || first === "'") {
    let closed = false;
    for (let i = 1; i < rawLine.length; i += 1) {
      const ch = rawLine[i];
      if (ch === first) {
        if (first === "'" && rawLine[i + 1] === "'") {
          key += "'";
          i += 1;
          continue;
        }
        pos = i + 1;
        closed = true;
        break;
      }
      if (first === '"' && ch === "\\" && i + 1 < rawLine.length) {
        const esc = rawLine[i + 1];
        if (esc === '"' || esc === "\\" || esc === "/") {
          key += esc;
        } else if (esc === "t") {
          key += "\t";
        } else if (esc === "n") {
          key += "\\n";
        } else {
          return { error: true };
        }
        i += 1;
        continue;
      }
      key += ch;
    }
    if (!closed) return { error: true };
  } else {
    const bare = /^([A-Za-z0-9_-]+)/.exec(rawLine);
    if (!bare) return null;
    key = bare[1];
    pos = bare[1].length;
  }
  const restMatch = /^[ \t]*:(.*)$/.exec(rawLine.slice(pos));
  if (!restMatch) return first === '"' || first === "'" ? { error: true } : null;
  if (!key || key.includes(".") || key.includes("\t")) return { error: true };
  return { key, rest: restMatch[1] };
}

export function parseTeamYamlUnpinnedLease(yamlText) {
  const lines = String(yamlText ?? "")
    .replace(/^\ufeff/, "")
    .split(/\r?\n/);
  const seenKeys = new Set();
  let value = null;

  for (const rawLine of lines) {
    if (/^[ \t]*(#.*)?$/.test(rawLine)) continue;
    if (/^(---|\.\.\.|%)/.test(rawLine) || /\t/.test(rawLine.match(/^[ \t]*/)[0])) {
      return {
        state: "error",
        warning: `guardrails: ${TEAM_CONFIG_REL} does not parse; unpinned_lease stays allow.`,
      };
    }
    const parsed = parseYamlTopLevelKey(rawLine);
    if (!parsed) continue;
    if (parsed.error || seenKeys.has(parsed.key)) {
      return {
        state: "error",
        warning: `guardrails: ${TEAM_CONFIG_REL} does not parse; unpinned_lease stays allow.`,
      };
    }
    seenKeys.add(parsed.key);
    if (parsed.key === "unpinned_lease") {
      value = parseSimpleYamlScalar(parsed.rest);
    }
  }
  if (value === null) return { state: "unset" };
  if (value === "block") return { state: "block" };
  if (value === "allow") return { state: "allow" };
  return {
    state: "allow",
    warning: `guardrails: ${TEAM_CONFIG_REL} sets unpinned_lease: '${value}', not allow or block; it stays allow.`,
  };
}

export function parseTeamYamlDenyOnCrash(yamlText) {
  const lines = String(yamlText ?? "")
    .replace(/^\ufeff/, "")
    .split(/\r?\n/);
  const entries = [];
  let inList = false;
  for (const rawLine of lines) {
    if (/^[ \t]*(#.*)?$/.test(rawLine)) continue;
    if (/^(---|\.\.\.|%)/.test(rawLine)) return { ok: false, entries: [] };
    if (inList) {
      const item = /^[ ]+-[ ]+(.*)$/.exec(rawLine);
      if (item) {
        entries.push(parseSimpleYamlScalar(item[1]));
        continue;
      }
      if (/^[^ ]/.test(rawLine)) inList = false;
    }
    const parsed = parseYamlTopLevelKey(rawLine);
    if (!parsed) continue;
    if (parsed.error) return { ok: false, entries: [] };
    if (parsed.key !== "deny_on_crash") continue;
    const rest = stripYamlCommentOutsideQuotes(parsed.rest.trim());
    if (!rest) {
      inList = true;
    } else if (rest.startsWith("[") && rest.endsWith("]")) {
      for (const part of rest.slice(1, -1).split(",")) {
        const clean = parseSimpleYamlScalar(part);
        if (clean) entries.push(clean);
      }
    } else {
      for (const part of parseSimpleYamlScalar(rest).split(",")) {
        if (part.trim()) entries.push(part.trim());
      }
    }
  }
  return { ok: true, entries };
}

export function defaultReadTeamUnpinnedLease(cwd, run = spawnSync) {
  const topRes = defaultGitRun(["-C", cwd, "rev-parse", "--show-toplevel"], run);
  if (topRes.status !== 0) return { state: "unset" };
  const root = String(topRes.stdout ?? "")
    .replaceAll("\r", "")
    .trim();
  if (!root) return { state: "unset" };
  const showRes = defaultGitRun(
    ["-C", root, "show", `refs/remotes/origin/HEAD:${TEAM_CONFIG_REL}`],
    run,
  );
  if (showRes.status !== 0) return { state: "unset" };
  return parseTeamYamlUnpinnedLease(showRes.stdout);
}

export function collectGitLocatingOpts({
  gi,
  subIdx,
  words,
  base,
  wrapperDirs,
  inheritedOpts,
}) {
  const opts = ["-C", base];
  for (const dir of wrapperDirs) opts.push("-C", dir);
  let j = gi + 1;
  while (j < subIdx) {
    const w = words[j];
    if (w === "-C" || w === "--git-dir" || w === "--work-tree" || w === "--namespace") {
      if (j + 1 < subIdx) opts.push(w, words[j + 1]);
      j += 2;
    } else if (
      w.startsWith("--git-dir=") ||
      w.startsWith("--work-tree=") ||
      w.startsWith("--namespace=")
    ) {
      opts.push(w);
      j += 1;
    } else if (
      w === "-c" ||
      w === "--config" ||
      w === "--config-env" ||
      w === "--super-prefix" ||
      w === "--attr-source" ||
      w === "--exec-path"
    ) {
      j += 2;
    } else {
      j += 1;
    }
  }
  if (inheritedOpts.length > 0) opts.push(...inheritedOpts);
  return opts;
}

export function extractInheritedLocatingOpts(gi, subIdx, words) {
  const opts = [];
  let j = gi + 1;
  while (j < subIdx) {
    const w = words[j];
    if (w === "--git-dir" || w === "--work-tree" || w === "--namespace") {
      if (j + 1 < subIdx) opts.push(w, words[j + 1]);
      j += 2;
    } else if (
      w.startsWith("--git-dir=") ||
      w.startsWith("--work-tree=") ||
      w.startsWith("--namespace=")
    ) {
      opts.push(w);
      j += 1;
    } else if (
      w === "-C" ||
      w === "-c" ||
      w === "--config" ||
      w === "--config-env" ||
      w === "--super-prefix" ||
      w === "--attr-source" ||
      w === "--exec-path"
    ) {
      j += 2;
    } else {
      j += 1;
    }
  }
  return opts;
}
