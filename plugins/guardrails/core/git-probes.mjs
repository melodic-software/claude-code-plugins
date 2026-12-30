import { spawnSync } from "node:child_process";
import path from "node:path";

export const TEAM_CONFIG_REL = "docs/conventions/guardrails.yaml";
export const TEAM_CONFIG_CANDIDATES = Object.freeze(["config/guardrails.yaml", TEAM_CONFIG_REL]);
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

function defaultGitRun(args, run = spawnSync) {
  return run("git", [...GIT_UNTRUSTED_ARGS, ...args], {
    encoding: "utf8",
    timeout: 5000,
    windowsHide: true,
  });
}

function stdoutText(res) {
  return String(res.stdout ?? "")
    .replaceAll("\r", "")
    .replace(/\n+$/, "");
}

export function defaultReadObjectFormat(locatingOpts, run = spawnSync) {
  const res = defaultGitRun([...locatingOpts, "rev-parse", "--show-object-format"], run);
  const out = `${res.stdout ?? ""}${res.stderr ?? ""}`.trim();
  if (res.status === 0 && out === "sha1") return { width: 40, error: "" };
  if (res.status === 0 && out === "sha256") return { width: 64, error: "" };
  return { width: 0, error: out || "could not read repository object format" };
}

const DISCARD_LOSS = path.join(import.meta.dirname, "..", "hooks", "discard-loss.sh");

export function defaultReadDiscardLoss(request, env, run = spawnSync) {
  const res = run("bash", [DISCARD_LOSS], {
    encoding: "utf8",
    env,
    input: JSON.stringify(request),
    timeout: 30_000,
    windowsHide: true,
  });
  return { safe: res.status === 0, why: String(res.stdout ?? "") };
}

const TRUE_CONFIG_VALUES = new Set(["", "true", "yes", "on", "1"]);

function readCommonDir(args, run) {
  const res = defaultGitRun(
    [...args, "rev-parse", "--path-format=absolute", "--git-common-dir"],
    run,
  );
  if (res.status !== 0) return null;
  return stdoutText(res);
}

function readToplevelOrGitDir(locatingOpts, run) {
  for (const flag of ["--show-toplevel", "--git-dir"]) {
    const res = defaultGitRun([...locatingOpts, "rev-parse", "--path-format=absolute", flag], run);
    if (res.status === 0) {
      const val = stdoutText(res);
      if (val) return val;
    }
  }
  return "";
}

function isPartialCloneSetting(raw) {
  const line = raw.replace(/\r$/, "");
  if (!line) return false;
  const sp = line.indexOf(" ");
  const key = sp >= 0 ? line.slice(0, sp) : line;
  const val = sp >= 0 ? line.slice(sp + 1) : "";
  return key === "extensions.partialclone" ? val !== "" : TRUE_CONFIG_VALUES.has(val.toLowerCase());
}

function isPartialClone(prefix, run) {
  const res = defaultGitRun(
    [
      ...prefix,
      "config",
      "--local",
      "--get-regexp",
      "^(extensions\\.partialclone|remote\\..*\\.promisor)$",
    ],
    run,
  );
  return (
    res.status === 0 &&
    String(res.stdout ?? "")
      .split("\n")
      .some(isPartialCloneSetting)
  );
}

const isAbsoluteSource = (sourcePath) =>
  sourcePath.startsWith("/") || /^[A-Za-z]:[\\/]/.test(sourcePath);

export function defaultReadLocalSourceState(
  chdirOpts,
  sourcePath,
  locatingOpts,
  run = spawnSync,
  sub = "",
) {
  let baseOpts = chdirOpts;
  if (sub !== "clone" && !isAbsoluteSource(sourcePath)) {
    const top = readToplevelOrGitDir(locatingOpts, run);
    if (top) baseOpts = ["-C", top];
  }
  const prefix = [...baseOpts, "-C", sourcePath];
  const srcCommon = readCommonDir(prefix, run);
  if (!srcCommon) return "";
  if (sub !== "clone" && readCommonDir(locatingOpts, run) === srcCommon) return "";
  const shallowRes = defaultGitRun([...prefix, "rev-parse", "--is-shallow-repository"], run);
  const shallow = shallowRes.status === 0 && stdoutText(shallowRes) === "true";
  const partial = isPartialClone(prefix, run);
  return [shallow && "shallow", partial && "partial"].filter(Boolean).join(" and ");
}

export function defaultReadRemoteUrl(locatingOpts, name, run = spawnSync) {
  const res = defaultGitRun(
    [...locatingOpts, "ls-remote", "--get-url", ...(name ? ["--", name] : [])],
    run,
  );
  if (res.status !== 0) return name || "";
  return stdoutText(res);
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

const YAML_QUOTED_OR_HASH_RE = /'(?:''|[^'])*(?:'|$)|"(?:\\[\s\S]|[^"])*(?:"|$)|#/g;

function stripYamlCommentOutsideQuotes(raw) {
  for (const { 0: found, index } of raw.matchAll(YAML_QUOTED_OR_HASH_RE)) {
    const startsComment = index === 0 || raw[index - 1] === " " || raw[index - 1] === "\t";
    if (found === "#" && startsComment) return raw.slice(0, index).trim();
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

const YAML_KEY_ESCAPES = new Map([
  ['"', '"'],
  ["\\", "\\"],
  ["/", "/"],
  ["t", "\t"],
  ["n", "\\n"],
]);

function readQuotedYamlKey(rawLine) {
  const single = /^'((?:''|[^'])*)'(?!')/.exec(rawLine);
  if (single) return { key: single[1].replaceAll("''", "'"), end: single[0].length };
  const double = /^"((?:\\[\s\S]|[^"\\])*)"/.exec(rawLine);
  if (!double) return null;
  const escapes = double[1].match(/\\[\s\S]/g) ?? [];
  if (escapes.some((esc) => !YAML_KEY_ESCAPES.has(esc[1]))) return null;
  const key = double[1].replace(/\\([\s\S])/g, (_, esc) => YAML_KEY_ESCAPES.get(esc));
  return { key, end: double[0].length };
}

function readBareYamlKey(rawLine) {
  const bare = /^[A-Za-z0-9_-]+/.exec(rawLine);
  return bare && { key: bare[0], end: bare[0].length };
}

function parseYamlTopLevelKey(rawLine) {
  const isQuoted = /^["']/.test(rawLine);
  const unread = isQuoted ? { error: true } : null;
  const found = isQuoted ? readQuotedYamlKey(rawLine) : readBareYamlKey(rawLine);
  if (!found) return unread;
  const { key, end } = found;
  const restMatch = /^[ \t]*:(.*)$/.exec(rawLine.slice(end));
  if (!restMatch) return unread;
  if (!key || key.includes(".") || key.includes("\t")) return { error: true };
  return { key, rest: restMatch[1] };
}

const isYamlDocumentLine = (line) => /^(---|\.\.\.|%)/.test(line);

const yamlContentLines = (yamlText) =>
  String(yamlText ?? "")
    .replace(/^\u{feff}/u, "")
    .split(/\r?\n/)
    .filter((line) => !/^[ \t]*(#.*)?$/.test(line));

function readUnpinnedLease(yamlText) {
  const seenKeys = new Set();
  let value = null;
  for (const rawLine of yamlContentLines(yamlText)) {
    if (isYamlDocumentLine(rawLine) || /^ *\t/.test(rawLine)) return { error: true };
    const parsed = parseYamlTopLevelKey(rawLine);
    if (!parsed) continue;
    if (parsed.error || seenKeys.has(parsed.key)) return { error: true };
    seenKeys.add(parsed.key);
    if (parsed.key === "unpinned_lease") value = parseSimpleYamlScalar(parsed.rest);
  }
  return { value };
}

export function parseTeamYamlUnpinnedLease(yamlText) {
  const { error, value } = readUnpinnedLease(yamlText);
  if (error) {
    return {
      state: "error",
      warning: `guardrails: ${TEAM_CONFIG_REL} does not parse; unpinned_lease stays allow.`,
    };
  }
  if (value === null) return { state: "unset" };
  if (value === "block" || value === "allow") return { state: value };
  return {
    state: "allow",
    warning: `guardrails: ${TEAM_CONFIG_REL} sets unpinned_lease: '${value}', not allow or block; it stays allow.`,
  };
}

function inlineYamlList(rest) {
  const isFlow = rest.startsWith("[") && rest.endsWith("]");
  const items = isFlow
    ? rest.slice(1, -1).split(",").map(parseSimpleYamlScalar)
    : parseSimpleYamlScalar(rest)
        .split(",")
        .map((part) => part.trim());
  return items.filter(Boolean);
}

export function parseTeamYamlDenyOnCrash(yamlText) {
  const failed = { ok: false, entries: [] };
  const entries = [];
  let inList = false;
  for (const rawLine of yamlContentLines(yamlText)) {
    if (isYamlDocumentLine(rawLine)) return failed;
    const item = inList && /^[ ]+-[ ]+(.*)$/.exec(rawLine);
    if (item) {
      entries.push(parseSimpleYamlScalar(item[1]));
      continue;
    }
    if (/^[^ ]/.test(rawLine)) inList = false;
    const parsed = parseYamlTopLevelKey(rawLine);
    if (parsed?.error) return failed;
    if (parsed?.key !== "deny_on_crash") continue;
    const rest = stripYamlCommentOutsideQuotes(parsed.rest.trim());
    if (rest) entries.push(...inlineYamlList(rest));
    else inList = true;
  }
  return { ok: true, entries };
}

function readTeamCandidateUnpinnedLease(root, rel, run) {
  const showRes = defaultGitRun(["-C", root, "show", `refs/remotes/origin/HEAD:${rel}`], run);
  if (showRes.status !== 0) return null;
  const parsed = parseTeamYamlUnpinnedLease(showRes.stdout);
  const warning = parsed.warning?.replace(TEAM_CONFIG_REL, rel);
  return { state: parsed.state, source: rel, warning };
}

export function defaultReadTeamUnpinnedLease(cwd, run = spawnSync) {
  const topRes = defaultGitRun(["-C", cwd, "rev-parse", "--show-toplevel"], run);
  if (topRes.status !== 0) return { state: "unset" };
  const root = String(topRes.stdout ?? "")
    .replaceAll("\r", "")
    .trim();
  if (!root) return { state: "unset" };
  const entries = TEAM_CONFIG_CANDIDATES.map((rel) =>
    readTeamCandidateUnpinnedLease(root, rel, run),
  ).filter(Boolean);
  const warning = entries
    .map((e) => e.warning)
    .filter(Boolean)
    .join("\n");
  const chosen = entries.find((e) => e.state === "block") ??
    entries.find((e) => e.state !== "unset") ?? { state: "unset" };
  const base = chosen.source
    ? { state: chosen.state, source: chosen.source }
    : { state: chosen.state };
  return warning ? { ...base, warning } : base;
}

const SKIPPED_VALUE_OPTS = new Set([
  "-C",
  "-c",
  "--config",
  "--config-env",
  "--super-prefix",
  "--attr-source",
  "--exec-path",
]);

function scanLocatingOpts(gi, subIdx, words, keepChdir) {
  const opts = [];
  let j = gi + 1;
  while (j < subIdx) {
    const w = words[j];
    if (["--git-dir", "--work-tree", "--namespace"].includes(w) || (w === "-C" && keepChdir)) {
      if (j + 1 < subIdx) opts.push(w, words[j + 1]);
      j += 2;
    } else if (/^--(?:git-dir|work-tree|namespace)=/.test(w)) {
      opts.push(w);
      j += 1;
    } else {
      j += SKIPPED_VALUE_OPTS.has(w) ? 2 : 1;
    }
  }
  return opts;
}

export function collectGitLocatingOpts({ gi, subIdx, words, base, wrapperDirs, inheritedOpts }) {
  return [
    "-C",
    base,
    ...wrapperDirs.flatMap((dir) => ["-C", dir]),
    ...scanLocatingOpts(gi, subIdx, words, true),
    ...inheritedOpts,
  ];
}

export function extractInheritedLocatingOpts(gi, subIdx, words) {
  return scanLocatingOpts(gi, subIdx, words, false);
}
