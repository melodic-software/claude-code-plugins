import { spawnSync } from "node:child_process";
import { accessSync, constants, existsSync } from "node:fs";
import path from "node:path";
import process from "node:process";

export {
  composeGitEffectiveDir,
  createShellVarState,
  envSSplit,
  extractBashSubject,
  gitAliasReparseCommand,
  isGitBinary,
  noteShellVars,
  preTaintNonLinearVars,
  resolveGitInvocation,
} from "./git-resolve.mjs";

const MAX_PARSES = 64;
const SHFMT_TIMEOUT_MS = 5000;
const SHELL_BINS = new Set(["bash", "sh", "zsh", "dash", "ksh", "mksh"]);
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

function decodeUnicodeCodePoint(hexDigits) {
  const cp = parseInt(hexDigits, 16);
  if (cp === 0) return "\0";
  if (cp > 0x10ffff) return "";
  if (cp >= 0xd800 && cp <= 0xdfff) return "\ufffd";
  return String.fromCodePoint(cp);
}

function decodeAnsiEscape(str, code, idx) {
  if (code === "x") {
    const m = /^[0-9a-fA-F]{1,2}/.exec(str.slice(idx + 1));
    if (m) return { text: String.fromCharCode(parseInt(m[0], 16)), nextIndex: idx + m[0].length };
  }
  if (code === "u" || code === "U") {
    const len = code === "u" ? 4 : 8;
    const m = new RegExp(`^[0-9a-fA-F]{1,${len}}`).exec(str.slice(idx + 1));
    if (m) return { text: decodeUnicodeCodePoint(m[0]), nextIndex: idx + m[0].length };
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

/**
 * Decode a Bash ANSI-C `$'...'` body, truncating at any decoded NUL byte (matching Bash's
 * C-string semantics) and never throwing on out-of-range Unicode code points.
 */
export function decodeAnsiC(str) {
  let out = "";
  for (let i = 0; i < str.length; i++) {
    if (str[i] === "\0") return out;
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
    if (decoded.text === "\0") return out;
    out += decoded.text;
    i = decoded.nextIndex;
  }
  return out;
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

function delimHasDblQuotedEscape(w) {
  return (w?.Parts ?? []).some(
    (p) =>
      p.Type === "DblQuoted" &&
      (p.Parts ?? []).some((x) => x.Type === "Lit" && String(x.Value ?? "").includes("\\")),
  );
}

const isHeredocRedirect = (o) => isHeredocOp(o) && o.Word != null;

const COMMAND_LIST_HOLDERS = new Set([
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

function multilineNodesExceptBodyAndListHolders(all) {
  return all.filter(
    (o) =>
      o.Pos?.Line != null &&
      o.End?.Line != null &&
      o.End.Line > o.Pos.Line &&
      !(("Cmd" in o || "Redirs" in o) && !("Type" in o)) &&
      !("Patterns" in o && !("Type" in o)) &&
      o.Type !== "BinaryCmd" &&
      !COMMAND_LIST_HOLDERS.has(o.Type) &&
      !isHeredocRedirect(o),
  );
}

function scanHeredocBodies(all, buf) {
  const substs = all
    .filter((o) => (o.Type === "CmdSubst" && !o.Backquotes) || o.Type === "ProcSubst")
    .map((o) => [o.Pos?.Offset ?? 0, o.End?.Offset ?? 0]);
  const heredocs = all
    .filter(isHeredocRedirect)
    .sort((a, b) => (a.OpPos?.Offset ?? 0) - (b.OpPos?.Offset ?? 0));
  const multiline = heredocs.length > 0 ? multilineNodesExceptBodyAndListHolders(all) : [];
  const starts = [];
  const bodies = [];
  const more = [];
  let prevStart = 0;
  let prevEnd = 0;

  for (const h of heredocs) {
    const opPos = h.OpPos?.Offset ?? 0;
    const opLine = h.OpPos?.Line;
    if (delimHasDblQuotedEscape(h.Word)) return { error: DBLQUOTED_ESCAPE_DELIM };
    const enclosing = substs.filter(([s, e]) => s < opPos && opPos < e).map(([, e]) => e);
    if (enclosing.length > 0) {
      const substEnd = Math.min(...enclosing);
      if (!buf.subarray(opPos, substEnd).includes(0x0a)) return { error: HEREDOC_AFTER_SUBST };
    }
    const nlIdx = buf.indexOf(0x0a, opPos);
    const lineEnd = nlIdx < 0 ? buf.length : nlIdx + 1;
    let start = h.Hdoc?.Pos?.Offset ?? -1;
    if (
      multiline.some((o) => o.Pos.Offset > opPos && o.Pos.Line === opLine) ||
      (start >= 0 && start !== lineEnd && (start !== prevEnd || prevStart < lineEnd))
    ) {
      return { error: HEREDOC_LINE_SPLIT };
    }
    const quoted = wordHasQuoteOrEsc(h.Word);
    const stripTabs = h.Op === "<<-";
    const delim = stripDelimQuotes(h.Word);
    const emptyInShfmt = start < 0;
    if (start < 0) {
      start = lineEnd;
      if (prevEnd > start) start = prevEnd;
    }
    let end = start;
    let closed = false;
    let firstLine = true;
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
      firstLine = false;
    }
    if (!closed) return { error: UNCLOSED_HEREDOC };
    if (emptyInShfmt && !firstLine) return { error: EMPTY_HEREDOC_CLOSES_LATER };
    prevStart = start;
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

const HASH_REPLACEMENT = Buffer.from(";_", "utf8");
const UNCLOSED_HEREDOC =
  "a here-doc with no closing delimiter line, so bash and the guards may disagree on where its text ends";
const EMPTY_HEREDOC_CLOSES_LATER =
  "a here-doc shfmt reads as empty whose closing line comes later, so bash and the guards may disagree on where its text ends";
const HEREDOC_AFTER_SUBST =
  "a here-doc whose text starts after the substitution that opens it ends, which shells read differently";
const DBLQUOTED_ESCAPE_DELIM =
  "a here-doc delimiter with a backslash inside double quotes, which bash and shfmt end on different lines";
const HEREDOC_LINE_SPLIT = "a here-doc whose text bash and shfmt may start on different lines";

function rewriteArrayHash(all, buf) {
  const arrays = all
    .filter((o) => o.Array != null)
    .map((o) => o.End?.Offset ?? 0)
    .sort((a, b) => a - b);
  let rewrittenBuf = null;
  let shift = 0;
  const inserts = [];
  for (const off of arrays) {
    if (buf[off] !== 0x23) continue;
    if (rewrittenBuf === null) rewrittenBuf = buf;
    const pos = off + shift;
    rewrittenBuf = Buffer.concat([
      rewrittenBuf.subarray(0, pos),
      HASH_REPLACEMENT,
      rewrittenBuf.subarray(pos + 1),
    ]);
    inserts.push(pos);
    shift += 1;
  }
  return { rewritten: rewrittenBuf === null ? null : rewrittenBuf.toString("utf8"), inserts };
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

function collectProvenTopLevelStmts(ast, isPrimary) {
  const proven = new Set();
  if (!isPrimary || !Array.isArray(ast?.Stmts)) return proven;
  for (const s of ast.Stmts) {
    if (!s || s.Background || s.Negated || (s.Redirs?.length ?? 0) > 0) continue;
    const cmd = s.Cmd;
    if (!cmd) continue;
    if (cmd.Type === "CallExpr" && (cmd.Args?.length ?? 0) === 0 && (cmd.Assigns?.length ?? 0) > 0) {
      proven.add(s);
    } else if (cmd.Type === "DeclClause" && String(cmd.Variant?.Value ?? "") !== "local") {
      proven.add(s);
    }
  }
  return proven;
}

function collectNonLinearStmts(all) {
  const nonLinear = new Set();
  for (const o of all) {
    if (o.Type !== "FuncDecl" && o.Type !== "ForClause" && o.Type !== "WhileClause") continue;
    for (const child of collectObjects(o)) {
      if (
        (Object.hasOwn(child, "Cmd") || Object.hasOwn(child, "Redirs")) &&
        !Object.hasOwn(child, "Type")
      ) {
        nonLinear.add(child);
      }
    }
  }
  return nonLinear;
}

function buildStatements(ast, all, buf, isPrimary) {
  const bodyRanges = all
    .filter((o) => o.Hdoc?.Pos != null)
    .map((o) => [o.Hdoc.Pos.Offset ?? 0, o.Hdoc.End?.Offset ?? 0]);
  const provenStmts = collectProvenTopLevelStmts(ast, isPrimary);
  const nonLinearStmts = collectNonLinearStmts(all);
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
    stmts.push({
      k: inHdoc,
      o: pos,
      words,
      meta: {
        provenAssign: inHdoc === 0 && provenStmts.has(o),
        nonLinear: nonLinearStmts.has(o),
      },
    });
  }
  stmts.sort((a, b) => a.k - b.k || a.o - b.o);
  return stmts;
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

function parseRecursive(command, state, { spanLabel = "", isPrimary = false } = {}) {
  const { segments, segmentMeta } = state;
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
  if (hd.error) {
    return { ok: false, error: hd.error, reason: formatParseError(hd.error, spanLabel, command) };
  }
  const bt = inspectBackticks(all, buf, hd.starts);
  if (bt.error) {
    return { ok: false, error: bt.error, reason: formatParseError(bt.error, spanLabel, command) };
  }
  for (const stmt of buildStatements(parsed.ast, all, buf, isPrimary)) {
    segments.push(stmt.words);
    segmentMeta.push(stmt.meta);
  }

  const arr = rewriteArrayHash(all, buf);
  if (arr.rewritten !== null) {
    const sub = parseRecursive(arr.rewritten, state, { spanLabel, isPrimary: false });
    if (!sub.ok) return sub;
    const err = checkSecondaryHeredocs("map", sub.heredocs, hd.bodies, arr.inserts);
    if (err) {
      return { ok: false, error: err, reason: formatParseError(err, spanLabel, arr.rewritten) };
    }
  }
  for (const extra of [...hd.more, ...bt.more]) {
    const sub = parseRecursive(extra.text, state, {
      spanLabel: extra.spanLabel,
      isPrimary: false,
    });
    if (!sub.ok) return sub;
    const err = checkSecondaryHeredocs(extra.kind, sub.heredocs, hd.bodies, []);
    if (err) {
      return { ok: false, error: err, reason: formatParseError(err, extra.spanLabel, extra.text) };
    }
  }
  return { ok: true, heredocs: hd.bodies };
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
  const segments = [];
  const segmentMeta = [];
  const state = { parses: 0, shfmtPath, run: options.run ?? spawnSync, segments, segmentMeta };
  const res = parseRecursive(command, state, { spanLabel: "", isPrimary: true });
  if (!res.ok) return res;
  return { ok: true, segments, segmentMeta };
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
