import { spawnSync } from "node:child_process";
import { accessSync, constants, existsSync } from "node:fs";
import path from "node:path";
import process from "node:process";

const MAX_PARSES = 64;
const SHFMT_TIMEOUT_MS = 5000;
const SUDO_BOOL_FLAGS = new Set("ABbeEHiKklnNPsSvV".split(""));
const SUDO_VALUE_OPTS = new Set([
  "-u",
  "-g",
  "-h",
  "-p",
  "-C",
  "-R",
  "-T",
  "-U",
  "-a",
  "-c",
  "-r",
  "-t",
  "--user",
  "--group",
  "--host",
  "--prompt",
  "--close-from",
  "--chroot",
  "--command-timeout",
  "--other-user",
  "--auth-type",
  "--login-class",
  "--role",
  "--type",
]);
const SHELL_KEYWORDS = new Set([
  "if",
  "then",
  "elif",
  "else",
  "while",
  "until",
  "for",
  "do",
  "case",
  "select",
  "coproc",
  "{",
  "}",
]);
const SHELL_BINS = new Set(["bash", "sh", "zsh", "dash", "ksh", "mksh"]);
const GIT_GLOBAL_VALUE_OPTS = new Set([
  "-C",
  "--git-dir",
  "--work-tree",
  "--namespace",
  "--super-prefix",
  "--attr-source",
  "--exec-path",
]);
const RESERVED_SHELL_VARS = new Set([
  "_",
  "REPLY",
  "MAPFILE",
  "OPTARG",
  "OPTIND",
  "PWD",
  "OLDPWD",
  "COPROC",
]);
const CLOSERS = {
  Block: "}",
  Subshell: ")",
  IfClause: "fi",
  WhileClause: "done",
  ForClause: "done",
  CaseClause: "esac",
};
const ANSI_SIMPLE = {
  a: "\x07",
  b: "\b",
  e: "\x1b",
  E: "\x1b",
  f: "\f",
  n: "\n",
  r: "\r",
  t: "\t",
  v: "\v",
  "\\": "\\",
  "'": "'",
  '"': '"',
  "?": "?",
};

function isExecutableFile(filePath) {
  try {
    accessSync(filePath, constants.X_OK);
    return true;
  } catch {
    return existsSync(filePath) && process.platform === "win32";
  }
}

export function resolveShfmt(env = process.env, platform = process.platform) {
  const pathEnv = env.PATH || env.Path || "";
  const sep = platform === "win32" ? ";" : ":";
  const names = platform === "win32" ? ["shfmt.exe", "shfmt"] : ["shfmt"];
  for (const dir of pathEnv.split(sep)) {
    if (!dir) continue;
    for (const name of names) {
      const cand = path.join(dir, name);
      if (isExecutableFile(cand)) return cand;
    }
  }
  const home = env.HOME || env.USERPROFILE || "";
  if (home) {
    for (const name of names) {
      const localCand = path.join(home, ".local", "bin", name);
      if (isExecutableFile(localCand)) return localCand;
    }
  }
  return null;
}

export function decodeAnsiC(str) {
  let out = "";
  for (let i = 0; i < str.length; i++) {
    if (str[i] !== "\\" || i + 1 >= str.length) {
      out += str[i];
      continue;
    }
    const next = str[++i];
    if (Object.hasOwn(ANSI_SIMPLE, next)) {
      out += ANSI_SIMPLE[next];
      continue;
    }
    const decoded = decodeAnsiEscape(str, next, i);
    out += decoded.text;
    i = decoded.nextIndex;
  }
  return out;
}

function decodeAnsiEscape(str, code, idx) {
  if (code === "x") {
    const m = /^[0-9a-fA-F]{1,2}/.exec(str.slice(idx + 1));
    if (m) return { text: String.fromCharCode(parseInt(m[0], 16)), nextIndex: idx + m[0].length };
  }
  if (code === "u" || code === "U") {
    const len = code === "u" ? 4 : 8;
    const m = new RegExp(`^[0-9a-fA-F]{1,${len}}`).exec(str.slice(idx + 1));
    if (m) return { text: String.fromCodePoint(parseInt(m[0], 16)), nextIndex: idx + m[0].length };
  }
  if (code >= "0" && code <= "7") {
    const m = /^[0-7]{1,3}/.exec(str.slice(idx));
    return {
      text: String.fromCharCode(parseInt(m[0], 8) & 0xff),
      nextIndex: idx + m[0].length - 1,
    };
  }
  if (code === "c" && idx + 1 < str.length) {
    return { text: String.fromCharCode(str.charCodeAt(idx + 1) & 0x1f), nextIndex: idx + 1 };
  }
  return { text: `\\${code}`, nextIndex: idx };
}

const litText = (s) =>
  String(s ?? "")
    .replace(/\\\n/g, "")
    .replace(/\\([\s\S])/g, "$1");

const dqText = (s) =>
  String(s ?? "")
    .replace(/\\\n/g, "")
    .replace(/\\(["\\$`])/g, "$1");

function sliceSpan(buf, node) {
  const start = node?.Pos?.Offset ?? 0;
  const end = node?.End?.Offset ?? start;
  return buf.subarray(start, end).toString("utf8");
}

function decodeWordParts(parts, buf) {
  let out = "";
  for (const p of parts ?? []) {
    if (p.Type === "Lit") {
      out += litText(p.Value);
    } else if (p.Type === "SglQuoted") {
      out += p.Dollar ? decodeAnsiC(p.Value ?? "") : (p.Value ?? "");
    } else if (p.Type === "DblQuoted") {
      for (const d of p.Parts ?? []) {
        out += d.Type === "Lit" ? dqText(d.Value) : sliceSpan(buf, d);
      }
    } else {
      out += sliceSpan(buf, p);
    }
  }
  return out;
}

function decodeAssign(assign, buf) {
  if (assign.Array != null) return sliceSpan(buf, assign);
  if (assign.Naked) {
    if (assign.Name) return String(assign.Name.Value ?? "");
    if (assign.Value) return decodeWordParts(assign.Value.Parts, buf);
    return sliceSpan(buf, assign);
  }
  const start = assign.Pos?.Offset ?? 0;
  const valStart = assign.Value?.Pos?.Offset ?? assign.End?.Offset ?? start;
  const prefix = buf.subarray(start, valStart).toString("utf8");
  return prefix + decodeWordParts(assign.Value?.Parts, buf);
}

function extractArgv(cmd, buf) {
  if (!cmd) return [];
  switch (cmd.Type) {
    case "CallExpr": {
      const items = [
        ...(cmd.Assigns ?? []).map((a) => ({ o: a.Pos?.Offset ?? 0, w: decodeAssign(a, buf) })),
        ...(cmd.Args ?? []).map((a) => ({
          o: a.Pos?.Offset ?? 0,
          w: decodeWordParts(a.Parts, buf),
        })),
      ];
      items.sort((a, b) => a.o - b.o);
      return items.map((e) => e.w);
    }
    case "DeclClause":
      return [
        String(cmd.Variant?.Value ?? ""),
        ...(cmd.Args ?? []).map((a) => decodeAssign(a, buf)),
      ];
    case "LetClause":
      return ["let", ...(cmd.Exprs ?? []).map((e) => sliceSpan(buf, e))];
    case "TestClause":
      return ["[[", sliceSpan(buf, cmd.X), "]]"];
    case "ForClause":
      if (cmd.Loop?.Type !== "WordIter") return [];
      return [
        "for",
        String(cmd.Loop.Name?.Value ?? ""),
        "in",
        ...(cmd.Loop.Items ?? []).map((w) => decodeWordParts(w.Parts, buf)),
      ];
    case "CaseClause":
      return ["case", decodeWordParts(cmd.Word?.Parts, buf), "in"];
    default:
      return [];
  }
}

function collectObjects(node, out = []) {
  if (Array.isArray(node)) {
    for (const v of node) collectObjects(v, out);
  } else if (node !== null && typeof node === "object") {
    out.push(node);
    for (const v of Object.values(node)) collectObjects(v, out);
  }
  return out;
}

const isHeredocOp = (o) => o.Op === "<<" || o.Op === "<<-";

function wordHasQuoteOrEsc(w) {
  for (const p of w?.Parts ?? []) {
    if (p.Type === "SglQuoted" || p.Type === "DblQuoted") return true;
    if (
      p.Type === "Lit" &&
      (String(p.Value ?? "").includes("\\") ||
        (p.End?.Offset ?? 0) - (p.Pos?.Offset ?? 0) !==
          Buffer.byteLength(String(p.Value ?? ""), "utf8"))
    ) {
      return true;
    }
  }
  return false;
}

function stripDelimQuotes(w) {
  return (w?.Parts ?? [])
    .map((p) => {
      if (p.Type === "Lit") return litText(p.Value);
      if (p.Value != null) return String(p.Value);
      return (p.Parts ?? []).map((x) => String(x.Value ?? "")).join("");
    })
    .join("");
}

function scanHeredocBodies(all, buf) {
  const heredocs = all
    .filter(isHeredocOp)
    .sort((a, b) => (a.OpPos?.Offset ?? 0) - (b.OpPos?.Offset ?? 0));
  const starts = [];
  const bodies = [];
  const more = [];
  let prevEnd = 0;

  for (const h of heredocs) {
    const opPos = h.OpPos?.Offset ?? 0;
    const quoted = wordHasQuoteOrEsc(h.Word);
    const stripTabs = h.Op === "<<-";
    const delim = stripDelimQuotes(h.Word);
    let start = h.Hdoc?.Pos?.Offset ?? -1;
    if (start < 0) {
      const nlIdx = buf.indexOf(0x0a, opPos);
      start = nlIdx < 0 ? buf.length : nlIdx + 1;
      if (prevEnd > start) start = prevEnd;
    }
    let end = start;
    let closed = false;
    while (end < buf.length) {
      const nlIdx = buf.indexOf(0x0a, end);
      const lineEnd = nlIdx < 0 ? buf.length : nlIdx;
      let line = buf.subarray(end, lineEnd).toString("utf8");
      end = nlIdx < 0 ? buf.length : nlIdx + 1;
      if (stripTabs) line = line.replace(/^\t+/, "");
      if (line === delim) {
        closed = true;
        break;
      }
    }
    prevEnd = end;
    starts.push(start);
    bodies.push({ start, end, quoted, closed, delim });
    if (!quoted) {
      const rawBody = buf.subarray(start, end).toString("utf8");
      if (rawBody.includes("\\\n")) {
        const op = stripTabs ? "<<-" : "<<";
        more.push({
          kind: "joined",
          spanLabel:
            "an unquoted here-doc body, its backslash-newlines joined, after a `: <<DELIMITER` first line",
          text: `: ${op}${delim}\n${rawBody.replaceAll("\\\n", "")}`,
        });
      }
    }
  }
  return { starts, bodies, more };
}

function inspectBackticks(all, buf, heredocStarts) {
  const more = [];
  for (const node of all) {
    if (node.Type !== "CmdSubst" || !node.Backquotes) continue;
    if (collectObjects(node).some(isHeredocOp)) {
      return { error: "a here-doc opened inside backticks, which bash reads differently" };
    }
    const start = node.Pos?.Offset ?? 0;
    const end = node.End?.Offset ?? start;
    if (heredocStarts.some((hs) => hs > start && hs < end)) {
      return {
        error: "a here-doc body that starts inside backticks, which bash reads differently",
      };
    }
    const inner = buf.subarray(start + 1, Math.max(start + 1, end - 1)).toString("utf8");
    const stripped = inner.replaceAll("\\\\", "").replaceAll("\\`", "");
    if (stripped.includes("`")) {
      return { error: "backticks bash would end at a different backtick" };
    }
    if (inner.includes("\\`")) {
      const unescaped = inner
        .replaceAll("\\\\", "\x01")
        .replaceAll("\\`", "`")
        .replaceAll("\\$", "$")
        .replaceAll("\x01", "\\");
      more.push({
        kind: "none",
        spanLabel:
          "the text inside backticks, its escaped backticks, dollars and backslashes unescaped",
        text: unescaped,
      });
    }
  }
  return { more };
}

function rewriteArrayHash(all, buf) {
  const arrays = all
    .filter((o) => o.Array != null)
    .map((o) => o.End?.Offset ?? 0)
    .sort((a, b) => a - b);
  let rewritten = null;
  let shift = 0;
  const inserts = [];
  for (const off of arrays) {
    if (buf[off] !== 0x23) continue;
    if (rewritten === null) rewritten = buf.toString("utf8");
    const pos = off + shift;
    rewritten = `${rewritten.slice(0, pos)};_${rewritten.slice(pos + 1)}`;
    inserts.push(pos);
    shift += 1;
  }
  return { rewritten, inserts };
}

function runShfmtJson(command, shfmtPath, run = spawnSync) {
  const res = run(shfmtPath, ["-ln", "bash", "--to-json"], {
    input: command,
    encoding: "utf8",
    timeout: SHFMT_TIMEOUT_MS,
    maxBuffer: 64 * 1024 * 1024,
    windowsHide: true,
  });
  if (res.error) {
    if (res.error.code === "ETIMEDOUT") {
      return { error: `shfmt ran past ${SHFMT_TIMEOUT_MS / 1000} s` };
    }
    return { error: `shfmt failed: ${res.error.message}` };
  }
  if (res.status !== 0) {
    const diag = run(shfmtPath, ["-ln", "bash"], {
      input: command,
      encoding: "utf8",
      timeout: SHFMT_TIMEOUT_MS,
      windowsHide: true,
    });
    const firstLine = (diag.stderr || "").split(/\r?\n/)[0]?.trim();
    return {
      error: firstLine
        ? `shfmt rejects it as bash: ${firstLine}`
        : `shfmt failed (status ${res.status})`,
    };
  }
  try {
    return { ast: JSON.parse(res.stdout) };
  } catch (err) {
    return { error: `shfmt JSON parse failed: ${err.message}` };
  }
}

function buildStatements(all, buf) {
  const bodyRanges = all
    .filter((o) => o.Hdoc?.Pos != null)
    .map((o) => [o.Hdoc.Pos.Offset ?? 0, o.Hdoc.End?.Offset ?? 0]);
  const stmts = [];
  for (const o of all) {
    if ((!Object.hasOwn(o, "Cmd") && !Object.hasOwn(o, "Redirs")) || Object.hasOwn(o, "Type")) {
      continue;
    }
    const argv = extractArgv(o.Cmd, buf);
    const redirs = o.Redirs ?? [];
    const words =
      argv.length > 0
        ? argv
        : o.Cmd != null && redirs.length > 0
          ? [CLOSERS[o.Cmd.Type] ?? ")"]
          : [];
    if (words.length === 0) continue;
    const pos = o.Pos?.Offset ?? 0;
    const inHdoc = bodyRanges.some(([a, b]) => pos >= a && pos < b) ? 1 : 0;
    stmts.push({ k: inHdoc, o: pos, words });
  }
  stmts.sort((a, b) => a.k - b.k || a.o - b.o);
  return stmts.map((s) => s.words);
}

function checkSecondaryHeredocs(kind, childBodies, parentBodies, inserts) {
  if (childBodies.length === 0) return null;
  if (kind === "joined" && childBodies.length === 1) return null;
  if (kind !== "map") return "a here-doc only a second reading of the command sees";
  for (const cb of childBodies) {
    const shiftStart = inserts.filter((pos) => pos < cb.start).length;
    const shiftEnd = inserts.filter((pos) => pos < cb.end).length;
    const s = cb.start - shiftStart;
    const e = cb.end - shiftEnd;
    if (!parentBodies.some((pb) => pb.start === s && pb.end === e)) {
      return "a here-doc only a second reading of the command sees";
    }
  }
  return null;
}

/**
 * Parse a Bash command into command segments (arrays of decoded words) using `shfmt -ln bash --to-json`.
 */
export function parseBashSegments(command, options = {}) {
  const shfmtPath = options.shfmtPath ?? resolveShfmt(options.env, options.platform);
  if (!shfmtPath) {
    return {
      ok: false,
      error: "shfmt is not on PATH",
      reason:
        "BLOCKED: the guard reads a command through shfmt and got no parse (shfmt is not on PATH), so it cannot check this call. Fix the syntax, or install shfmt and jq, then reissue the call.",
    };
  }
  const state = { parses: 0, shfmtPath, run: options.run ?? spawnSync };
  const segments = [];
  const res = parseRecursive(command, state, segments, "");
  if (!res.ok) return res;
  return { ok: true, segments };
}

function stripControlChars(str) {
  let out = "";
  for (const ch of str) {
    const code = ch.charCodeAt(0);
    if (code >= 0x20 && code !== 0x7f) out += ch;
  }
  return out;
}

function formatParseError(detail, spanLabel, cmdText) {
  if (!spanLabel) {
    return `BLOCKED: the guard reads a command through shfmt and got no parse (${detail}), so it cannot check this call. Fix the syntax, or install shfmt and jq, then reissue the call.`;
  }
  let sample = stripControlChars(cmdText.slice(0, 256).replaceAll("\n", " "));
  if (sample.length > 60) sample = `${sample.slice(0, 60)}...`;
  return `BLOCKED: the guard reads text it lifted from the command through shfmt and got no parse (${detail}), so it cannot check this call. Lifted text: ${spanLabel}. A line:col in that reason counts from the start of that text, not of the command; the text begins: "${sample}". Fix the syntax there, or install shfmt and jq, then reissue the call.`;
}

function parseRecursive(command, state, segments, spanLabel) {
  state.parses += 1;
  if (state.parses > MAX_PARSES) {
    const detail = `more than ${MAX_PARSES} parses for one command (nested second readings)`;
    return { ok: false, error: detail, reason: formatParseError(detail, spanLabel, command) };
  }
  const parsed = runShfmtJson(command, state.shfmtPath, state.run);
  if (parsed.error) {
    return {
      ok: false,
      error: parsed.error,
      reason: formatParseError(parsed.error, spanLabel, command),
    };
  }
  const all = collectObjects(parsed.ast);
  if (all.some((o) => o.Type === "ExtGlob")) {
    const detail = "an extglob pattern, which shfmt and bash do not read the same way";
    return { ok: false, error: detail, reason: formatParseError(detail, spanLabel, command) };
  }
  const buf = Buffer.from(command, "utf8");
  const hd = scanHeredocBodies(all, buf);
  const bt = inspectBackticks(all, buf, hd.starts);
  if (bt.error) {
    return { ok: false, error: bt.error, reason: formatParseError(bt.error, spanLabel, command) };
  }
  for (const seg of buildStatements(all, buf)) segments.push(seg);

  const arr = rewriteArrayHash(all, buf);
  if (arr.rewritten !== null) {
    const sub = parseRecursive(arr.rewritten, state, segments, spanLabel);
    if (!sub.ok) return sub;
    const err = checkSecondaryHeredocs("map", sub.heredocs, hd.bodies, arr.inserts);
    if (err)
      return { ok: false, error: err, reason: formatParseError(err, spanLabel, arr.rewritten) };
  }
  for (const extra of [...hd.more, ...bt.more]) {
    const sub = parseRecursive(extra.text, state, segments, extra.spanLabel);
    if (!sub.ok) return sub;
    const err = checkSecondaryHeredocs(extra.kind, sub.heredocs, hd.bodies, []);
    if (err)
      return { ok: false, error: err, reason: formatParseError(err, extra.spanLabel, extra.text) };
  }
  return { ok: true, heredocs: hd.bodies };
}

export function envSSplit(str) {
  const words = [];
  let word = "";
  let have = false;
  for (let i = 0; i < str.length; i++) {
    const c = str[i];
    if (c === "'") {
      i++;
      while (i < str.length && str[i] !== "'") word += str[i++];
      have = true;
    } else if (c === '"') {
      i++;
      while (i < str.length && str[i] !== '"') {
        if (str[i] === "\\" && i + 1 < str.length) i++;
        word += str[i++];
      }
      have = true;
    } else if (c === "\\") {
      if (i + 1 < str.length) word += str[++i];
      have = true;
    } else if (c === " " || c === "\t") {
      if (have) {
        words.push(word);
        word = "";
        have = false;
      }
    } else {
      word += c;
      have = true;
    }
  }
  if (have) words.push(word);
  return words;
}

function encodeMsvcrtArg(word) {
  if (word && !/[\s"]/.test(word)) return word;
  let enc = '"';
  let backslashes = 0;
  for (const ch of word) {
    if (ch === "\\") {
      backslashes++;
      continue;
    }
    if (ch === '"') backslashes = 2 * backslashes + 1;
    enc += "\\".repeat(backslashes) + ch;
    backslashes = 0;
  }
  return `${enc}${"\\".repeat(2 * backslashes)}"`;
}

const WSL_VALUE_OPTS = new Set([
  "-d",
  "--distribution",
  "--distribution-id",
  "-u",
  "--user",
  "--cd",
  "--parent-console",
]);
const SHELL_VALUE_OPTS = new Set(["-o", "+o", "-O", "+O", "--rcfile", "--init-file"]);

function wslOperand(args) {
  let i = 0;
  let execMode = false;
  if (
    i < args.length &&
    /^\{?[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\}?$/.test(args[i])
  ) {
    i++;
  }
  if (i < args.length && args[i] === "~") i++;
  while (i < args.length) {
    const a = args[i];
    if (a === "--") {
      i++;
      break;
    }
    if (a === "-e" || a === "--exec") {
      execMode = true;
      i++;
      break;
    }
    if (a === "--shell-type") {
      execMode = execMode || args[i + 1] === "none";
      i += 2;
    } else if (WSL_VALUE_OPTS.has(a)) {
      i += 2;
    } else if (a.startsWith("-")) {
      i++;
    } else {
      break;
    }
  }
  if (i >= args.length) return null;
  const tail = args.slice(i);
  if (!execMode) return tail.map(encodeMsvcrtArg).join(" ");
  return tail
    .map((w) => (/^[[\]A-Za-z0-9_./:=+,@%~*?^-]+$/.test(w) ? w : `'${w.replaceAll("'", "'\\''")}'`))
    .join(" ");
}

export function shellCOperand(words, platform = process.platform) {
  let i = 0;
  while (i < words.length && words[i].includes("=") && !words[i].startsWith("-")) i++;
  if (i >= words.length) return null;
  let base = words[i].split(/[/\\]/).pop() ?? "";
  if (base.toLowerCase().replace(/\.exe$/, "") === "wsl") return wslOperand(words.slice(i + 1));
  if (platform === "win32") base = base.toLowerCase().replace(/\.exe$/, "");
  if (!SHELL_BINS.has(base)) return null;
  return extractShellCOperandArg(words, i + 1);
}

function extractShellCOperandArg(words, startIdx) {
  let i = startIdx;
  let hasC = false;
  while (i < words.length) {
    const tok = words[i];
    if (tok === "--") {
      i++;
      break;
    }
    if (SHELL_VALUE_OPTS.has(tok)) {
      i += 2;
      continue;
    }
    if (!tok.startsWith("-")) break;
    if (/^-[A-Za-z]+$/.test(tok) && tok.includes("c")) hasC = true;
    i++;
  }
  return hasC && i < words.length ? words[i] : null;
}

export function createShellVarState() {
  return { vars: new Map(), stale: false };
}

const DECL_VAR_BUILTINS = new Set(["export", "declare", "typeset", "local", "readonly"]);
const KILL_VAR_BUILTINS = new Set([
  "read",
  "unset",
  "mapfile",
  "readarray",
  "getopts",
  "for",
  "select",
  "printf",
]);
const STALE_VAR_BUILTINS = new Set(["eval", "source", "."]);

function recordAssignWord(state, word) {
  const eq = word.indexOf("=");
  const rawName = eq >= 0 ? word.slice(0, eq) : word;
  if (!/^[A-Za-z_][A-Za-z0-9_]*\+?$/.test(rawName)) return;
  const val = eq >= 0 ? word.slice(eq + 1) : "";
  const name = rawName.replace(/\+$/, "");
  const unsafe =
    eq < 0 ||
    rawName.endsWith("+") ||
    /[$`(]/.test(val) ||
    (state.vars.has(name) && state.vars.get(name) !== val);
  state.vars.set(name, unsafe ? "$" : val);
}

export function noteShellVars(state, words) {
  if (state.stale) {
    for (const k of state.vars.keys()) state.vars.set(k, "$");
    state.stale = false;
  }
  const first = words[0] ?? "";
  if (STALE_VAR_BUILTINS.has(first)) {
    state.stale = true;
    return;
  }
  if (KILL_VAR_BUILTINS.has(first)) {
    for (const a of words.slice(1)) {
      if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(a)) state.vars.set(a, "$");
    }
    return;
  }
  let assignWords = null;
  if (/^[A-Za-z_][^=]*=/.test(first)) {
    if (!words.every((w) => /^[A-Za-z_][A-Za-z0-9_]*\+?=/.test(w))) return;
    assignWords = words;
  } else if (DECL_VAR_BUILTINS.has(first)) {
    assignWords = words.slice(1);
  }
  if (!assignWords) return;
  for (const a of assignWords) recordAssignWord(state, a);
}

export function isGitBinary(word, platform = process.platform) {
  const base =
    String(word ?? "")
      .split(/[/\\]/)
      .pop() ?? "";
  const lc = base.toLowerCase();
  if (lc === "git.exe" || lc === "git.cmd") return true;
  return platform === "win32" ? lc === "git" : base === "git";
}

function recordWrapperChdir(wrapperDirs, slot, dir) {
  if (!dir) return slot;
  if (slot < 0) {
    wrapperDirs.push(dir);
    return wrapperDirs.length - 1;
  }
  wrapperDirs[slot] = dir;
  return slot;
}

function stepEnvFlag(state, etok, wrapperDirs) {
  const { words, i } = state;
  if (etok === "--") {
    state.i += 1;
    state.pastOpt = true;
  } else if (
    etok.startsWith("-S") ||
    etok === "--split-string" ||
    etok.startsWith("--split-string=")
  ) {
    const takesNext = etok === "-S" || etok === "--split-string";
    const sval = takesNext
      ? (words[i + 1] ?? "")
      : etok.startsWith("--split-string=")
        ? etok.slice("--split-string=".length)
        : etok.slice(2);
    state.words = [...envSSplit(sval), ...words.slice(i + (takesNext ? 2 : 1))];
    state.i = 0;
    state.resetFallback = true;
  } else if (etok === "-C" || etok === "--chdir") {
    if (i + 1 < words.length)
      state.envSlot = recordWrapperChdir(wrapperDirs, state.envSlot, words[i + 1]);
    state.i += 2;
  } else if (etok.startsWith("--chdir=")) {
    state.envSlot = recordWrapperChdir(wrapperDirs, state.envSlot, etok.slice("--chdir=".length));
    state.i += 1;
  } else if (etok.startsWith("-C")) {
    state.envSlot = recordWrapperChdir(wrapperDirs, state.envSlot, etok.slice(2));
    state.i += 1;
  } else {
    state.i += etok === "-u" || etok === "--unset" ? 2 : 1;
  }
}

function unwrapEnv(inputWords, idx, wrapperDirs) {
  const state = {
    words: inputWords,
    i: idx + 1,
    pastOpt: false,
    envSlot: -1,
    resetFallback: false,
  };
  while (state.i < state.words.length) {
    const cur = state.words[state.i];
    if (!state.pastOpt && cur.startsWith("-")) {
      let etok = cur;
      while (/^-[i0v](.+)$/.test(etok)) etok = `-${etok.slice(2)}`;
      stepEnvFlag(state, etok, wrapperDirs);
    } else if (cur.includes("=")) {
      state.pastOpt = true;
      state.i += 1;
    } else {
      break;
    }
  }
  return { words: state.words, nextIndex: state.i, resetFallback: state.resetFallback };
}

function unwrapSudo(words, idx, wrapperDirs) {
  let i = idx + 1;
  let sudoSlot = -1;
  while (i < words.length && words[i].startsWith("-")) {
    let stok = words[i];
    while (stok.length > 2 && stok[0] === "-" && SUDO_BOOL_FLAGS.has(stok[1])) {
      stok = `-${stok.slice(2)}`;
    }
    if (stok === "--") {
      i++;
      break;
    }
    if (stok === "-D" || stok === "--chdir") {
      if (i + 1 < words.length) sudoSlot = recordWrapperChdir(wrapperDirs, sudoSlot, words[i + 1]);
      i += 2;
    } else if (stok.startsWith("--chdir=")) {
      sudoSlot = recordWrapperChdir(wrapperDirs, sudoSlot, stok.slice("--chdir=".length));
      i++;
    } else if (stok.startsWith("-D")) {
      sudoSlot = recordWrapperChdir(wrapperDirs, sudoSlot, stok.slice(2));
      i++;
    } else if (SUDO_VALUE_OPTS.has(stok)) {
      i += 2;
    } else {
      i++;
    }
  }
  return i;
}

function unwrapNiceOrTimeout(words, idx, valueOpts, trailingRe) {
  let i = idx + 1;
  while (i < words.length && words[i].startsWith("-")) {
    i += valueOpts.has(words[i]) ? 2 : 1;
  }
  if (i < words.length && trailingRe.test(words[i])) i++;
  return { words, nextIndex: i };
}

function unwrapBuiltinWrapper(base, words, idx, fb) {
  let i = idx + 1;
  while (i < words.length && words[i].startsWith("-") && words[i] !== "--") {
    if (base === "command" && /[vV]/.test(words[i])) {
      return { done: true, gi: fb, opaque: true };
    }
    if (words[i] === "-a") i++;
    i++;
  }
  if (i < words.length && words[i] === "--") i++;
  return { words, nextIndex: i };
}

const NICE_VALUE_OPTS = new Set(["-n", "--adjustment"]);
const TIMEOUT_VALUE_OPTS = new Set(["-s", "--signal", "-k", "--kill-after"]);
const PASSTHROUGH_WRAPPERS = new Set(["command", "exec", "builtin", "eval", "!"]);

function unwrapWrapper(base, words, idx, wrapperDirs, fb) {
  if (base === "env") return unwrapEnv(words, idx, wrapperDirs);
  if (base === "sudo") return { words, nextIndex: unwrapSudo(words, idx, wrapperDirs) };
  if (base === "nice" || base === "nohup") {
    return unwrapNiceOrTimeout(words, idx, NICE_VALUE_OPTS, /^-?[0-9]+$/);
  }
  if (base === "timeout") {
    return unwrapNiceOrTimeout(words, idx, TIMEOUT_VALUE_OPTS, /^[0-9]+(\.[0-9]+)?(s|m|h|d)?$/);
  }
  if (PASSTHROUGH_WRAPPERS.has(base)) return unwrapBuiltinWrapper(base, words, idx, fb);
  if (base === "time") {
    const next = idx + 1;
    return { words, nextIndex: words[next] === "-p" ? next + 1 : next };
  }
  return SHELL_KEYWORDS.has(base) ? { words, nextIndex: idx + 1 } : null;
}

function trySpliceVar(tok, idx, words, varState, platform) {
  if (!varState || varState.vars.has("IFS")) return null;
  const m = /^\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))$/.exec(tok);
  if (!m) return null;
  const varName = m[1] || m[2];
  if (RESERVED_SHELL_VARS.has(varName) || varName.startsWith("BASH")) return null;
  const val = varState.vars.get(varName);
  if (val === undefined || val === "$") return null;
  const split = val.trim() ? val.trim().split(/[ \t\n]+/) : [];
  const origResolved = resolveGitIndex(words, null, platform, true);
  let opaqueSub = -1;
  if (origResolved) {
    const origSub = resolveGitSubcommand(origResolved.gi, origResolved.words);
    if (origSub && origSub.subIdx > idx) opaqueSub = origSub.subIdx - 1 + split.length;
  }
  const nextWords = [...words.slice(0, idx), ...split, ...words.slice(idx + 1)];
  const candidate = resolveGitIndex(nextWords, null, platform, true);
  if (!candidate) return null;
  if (opaqueSub >= 0) {
    const candSub = resolveGitSubcommand(candidate.gi, candidate.words);
    if (!candSub || candSub.subIdx !== opaqueSub) return null;
  }
  return candidate;
}

function isPlainNonGitWord(tok) {
  const lastSeg = tok.split(/[/\\]/).pop() ?? "";
  return !/[$`(]/.test(tok) || /^[A-Za-z0-9._+-]+$/.test(lastSeg);
}

function isOpaqueAssignFallback(tok) {
  return !/^[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=/.test(tok) && /[$`]/.test(tok);
}

function fallbackResult(words, fb, wrapperDirs) {
  return fb >= 0 ? { words, gi: fb, opaque: true, wrapperDirs } : null;
}

function resolveGitIndex(inputWords, varState, platform, frozen = false) {
  if (!frozen && varState) noteShellVars(varState, inputWords);
  let words = [...inputWords];
  const wrapperDirs = [];
  let i = 0;
  let fb = -1;
  let spliced = false;

  while (i < words.length) {
    const tok = words[i];
    if (tok.includes("=")) {
      if (fb < 0 && isOpaqueAssignFallback(tok)) fb = i;
      i++;
      continue;
    }
    const unwrapped = unwrapWrapper(tok.split("/").pop() ?? "", words, i, wrapperDirs, fb);
    if (unwrapped) {
      if (unwrapped.done) return fallbackResult(words, unwrapped.gi, wrapperDirs);
      words = unwrapped.words;
      i = unwrapped.nextIndex;
      if (unwrapped.resetFallback) fb = -1;
      continue;
    }
    if (isGitBinary(tok, platform)) return { words, gi: i, opaque: false, wrapperDirs };
    if (isPlainNonGitWord(tok)) return fallbackResult(words, fb, wrapperDirs);
    if (!spliced && !frozen) {
      spliced = true;
      const splicedRes = trySpliceVar(tok, i, words, varState, platform);
      if (splicedRes)
        return { ...splicedRes, wrapperDirs: [...wrapperDirs, ...splicedRes.wrapperDirs] };
    }
    if (fb < 0) fb = i;
    i++;
  }
  return fallbackResult(words, fb, wrapperDirs);
}

function resolveGitSubcommand(gi, words) {
  const configEntries = [];
  let j = gi + 1;
  while (j < words.length) {
    const gw = words[j];
    if (
      gw === "-c" ||
      gw === "--config" ||
      gw === "--config-env" ||
      gw.startsWith("--config=") ||
      gw.startsWith("--config-env=")
    ) {
      const kind = gw.startsWith("--config-env") ? "env" : "inline";
      if (gw.includes("=")) {
        configEntries.push({ value: gw.slice(gw.indexOf("=") + 1), kind });
      } else if (++j < words.length) {
        configEntries.push({ value: words[j], kind });
      } else {
        break;
      }
      j++;
      continue;
    }
    if (GIT_GLOBAL_VALUE_OPTS.has(gw)) {
      j += 2;
      continue;
    }
    if (gw.startsWith("-")) {
      j++;
      continue;
    }
    return { sub: gw, subIdx: j, configEntries };
  }
  return null;
}

function resolveGitAliasExpansion(sub, configEntries) {
  const target = `alias.${sub.toLowerCase()}`;
  const cmdTarget = `${target}.command`;
  let plainExp = "";
  let plainKind = "";
  let cmdExp = "";
  let cmdKind = "";

  for (const entry of configEntries) {
    const eq = entry.value.indexOf("=");
    const key = (eq >= 0 ? entry.value.slice(0, eq) : entry.value).toLowerCase();
    const val = eq >= 0 ? entry.value.slice(eq + 1) : "";
    if (key === target) {
      plainExp = val;
      plainKind = entry.kind;
    } else if (key === cmdTarget) {
      cmdExp = val;
      cmdKind = entry.kind;
    }
  }
  if (plainKind === "env" || cmdKind === "env") return { term: "config-env", expansions: [] };
  const expansions = [];
  if (plainKind) expansions.push(plainExp);
  if (cmdKind) expansions.push(cmdExp);
  return { term: expansions.length > 0 ? "inline" : "none", expansions };
}

export function resolveGitInvocation(words, varState, platform = process.platform) {
  const resolved = resolveGitIndex(words, varState, platform, false);
  if (!resolved) return null;
  const subInfo = resolveGitSubcommand(resolved.gi, resolved.words);
  if (!subInfo) return null;
  const alias = resolveGitAliasExpansion(subInfo.sub, subInfo.configEntries);
  return {
    gi: resolved.gi,
    words: resolved.words,
    wrapperDirs: resolved.wrapperDirs,
    opaque: resolved.opaque,
    sub: subInfo.sub,
    subIdx: subInfo.subIdx,
    configEntries: subInfo.configEntries,
    aliasTerm: alias.term,
    aliasExpansions: alias.expansions,
  };
}

export function gitAliasReparseCommand(exp, extraArgs) {
  let body = exp.slice(1);
  for (const a of extraArgs) {
    body += ` '${a.replaceAll("'", "'\\''")}'`;
  }
  return body;
}

export function composeGitEffectiveDir(base, locatingOpts) {
  let current = base;
  for (let i = 0; i + 1 < locatingOpts.length; i++) {
    if (locatingOpts[i] !== "-C") continue;
    const arg = locatingOpts[++i];
    current = arg.startsWith("/") || /^[A-Za-z]:[/\\]/.test(arg) ? arg : `${current}/${arg}`;
  }
  return current;
}

function consumeToken(cmd) {
  const first = cmd.split(/\s/, 1)[0] ?? "";
  return { first, rest: cmd.slice(first.length).trimStart() };
}

function skipSudoPrefix(cmd) {
  let current = cmd;
  while (current) {
    const { first, rest } = consumeToken(current);
    if (!first.startsWith("-") || /["']/.test(first)) break;
    if (first === "--") return rest;
    let stok = first;
    while (stok.length > 2 && stok[0] === "-" && SUDO_BOOL_FLAGS.has(stok[1])) {
      stok = `-${stok.slice(2)}`;
    }
    current = SUDO_VALUE_OPTS.has(stok) ? consumeToken(rest).rest : rest;
  }
  return current;
}

export function extractBashSubject(toolName, command) {
  if (toolName !== "Bash") return toolName;
  let cmd = String(command ?? "").trimStart();
  let { first, rest } = consumeToken(cmd);
  while (cmd && /\s/.test(cmd) && !/["']/.test(first)) {
    if (first.includes("=")) {
      cmd = rest;
    } else if ((first.split("/").pop() ?? "") === "sudo") {
      cmd = skipSudoPrefix(rest);
    } else {
      break;
    }
    ({ first, rest } = consumeToken(cmd));
  }
  if (!/["']/.test(first) && !/^[a-zA-Z_][a-zA-Z0-9_]*(\[.*\])?\+?=/.test(first)) {
    const base = first.split("/").pop() ?? "";
    if (base) return `Bash:${base}`;
  }
  return toolName;
}
