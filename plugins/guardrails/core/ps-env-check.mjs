const READONLY_CMDLETS = new Set([
  "gps",
  "ps",
  "gcim",
  "gwmi",
  "gci",
  "ls",
  "dir",
  "gi",
  "gc",
  "cat",
  "type",
  "gsv",
  "gcm",
  "gmo",
  "gv",
  "gl",
  "pwd",
  "where-object",
  "where",
  "?",
  "select-object",
  "select",
  "foreach-object",
  "foreach",
  "%",
  "sort-object",
  "sort",
  "measure-object",
  "measure",
  "group-object",
  "group",
  "format-table",
  "ft",
  "format-list",
  "fl",
  "format-wide",
  "fw",
  "out-string",
  "out-host",
  "oh",
  "out-null",
  "write-output",
  "write",
  "echo",
  "write-host",
  "select-string",
  "sls",
  "test-path",
  "resolve-path",
  "rvpa",
  "split-path",
  "join-path",
  "compare-object",
  "compare",
  "diff",
  "convertto-json",
  "convertfrom-json",
  "convertto-csv",
  "if",
  "else",
  "elseif",
  "in",
  "return",
]);

const ENV_WRITE_HEADS = new Set([
  "function",
  "filter",
  "set-alias",
  "sal",
  "new-alias",
  "nal",
  "add-type",
  "new-psdrive",
  "ndr",
  "mount",
  "invoke-command",
  "icm",
]);

const ITEM_WRITE_HEADS = new Set([
  "set-item",
  "si",
  "new-item",
  "ni",
  "mkdir",
  "md",
  "set-content",
  "sc",
  "add-content",
  "ac",
  "copy-item",
  "cpi",
  "copy",
  "cp",
  "move-item",
  "mi",
  "move",
  "mv",
  "rename-item",
  "rni",
  "ren",
  "set-itemproperty",
  "sp",
  "new-itemproperty",
  "copy-itemproperty",
  "cpp",
  "move-itemproperty",
  "mp",
  "rename-itemproperty",
  "rnp",
]);

const CD_HEADS = new Set(["set-location", "sl", "cd", "chdir", "push-location", "pushd"]);

const GIT_INTERROGATION_SUBS = new Set([
  "status",
  "log",
  "show",
  "diff",
  "rev-parse",
  "ls-files",
  "ls-tree",
  "cat-file",
  "describe",
  "blame",
  "shortlog",
  "for-each-ref",
  "show-ref",
  "merge-base",
  "rev-list",
  "name-rev",
  "count-objects",
  "version",
  "cherry",
  "range-diff",
  "check-ignore",
  "check-attr",
]);

const GIT_INTERROGATION_GLOBAL_FLAGS = new Set([
  "--no-pager",
  "-P",
  "--no-optional-locks",
  "--literal-pathspecs",
]);

const CMP_OP_RE =
  /(^|[^a-zA-Z0-9_-])-[ci]?(eq|ne|in|notin|contains|notcontains|like|notlike|match|notmatch|lt|le|gt|ge)$/;

export const GIT_WORD_RE = /(^|[\s;|&(){}"'/\\:=])git(?:\.exe)?([^a-z0-9_/\\]|$)/;
export const IEX_WORD_RE = /(^|[^a-z0-9_-])(?:iex|invoke-expression)([^a-z0-9_-]|$)/;
export const LAUNCHER_PATTERN = "(?:start-process|saps|start|pwsh|powershell|cmd|wsl)(?:\\.exe)?";
const LAUNCHER_RE = new RegExp(String.raw`(^|[\s;|&(])${LAUNCHER_PATTERN}(?:\s|$)`);
const LAUNCHER_ASSIGN_RE = new RegExp(
  String.raw`(^|[\s;|&(])\$[a-z_][a-z0-9_]*(?::[a-z_][a-z0-9_]*)?\s*=\s*${LAUNCHER_PATTERN}(?:\s|$)`,
);

export function chompTrailingNewlines(s) {
  return String(s ?? "").replace(/(?:\r?\n)+$/, "");
}

function isComparisonOperandContext(prefix) {
  let p = prefix;
  for (let hops = 0; hops < 16; hops++) {
    p = p.trimEnd();
    if (CMP_OP_RE.test(p.slice(-16))) return true;
    if (p.endsWith("(")) {
      p = p.slice(0, -1).trimEnd();
      if (p.endsWith("@")) p = p.slice(0, -1);
    } else if (p.endsWith(",")) {
      p = p.slice(0, -1);
      const m = /^(.*[,()\s])[^,()\s]*$/.exec(p);
      p = m ? m[1] : "";
    } else {
      return false;
    }
  }
  return false;
}

function scanQuotedSpanEnd(text, startIdx, quote) {
  for (let j = startIdx + 1; j < text.length; j++) {
    const c = text[j];
    if (c === "\n") return { found: false, end: j };
    if ((quote === '"' && c === "`") || (c === quote && text[j + 1] === quote)) {
      while (j < text.length && text[j] !== "\n") j++;
      return { found: false, end: j };
    }
    if (c === quote) return { found: true, end: j };
  }
  return { found: false, end: text.length };
}

function formatOpaqueReplacement(quote, inner) {
  if (!inner) return "";
  if (inner.startsWith("-") && quote === '"' && inner.includes("$")) return "-_q_";
  if (quote === '"' && inner.includes("$")) return "$q";
  return "_q_";
}

export function walkQuotedSpans(text, mode) {
  let out = "";
  let sawExpandable = false;
  let i = 0;
  while (i < text.length) {
    const q = text[i];
    if (q !== "'" && q !== '"') {
      out += q;
      i++;
      continue;
    }
    if (q === '"') sawExpandable = true;
    const { found, end } = scanQuotedSpanEnd(text, i, q);
    if (!found) {
      out += text.slice(i, end);
      i = end;
      continue;
    }
    if (mode === "opaque") {
      out += formatOpaqueReplacement(q, text.slice(i + 1, end));
    } else if (mode === "cmpoperand") {
      out += isComparisonOperandContext(out) ? "_q_" : text.slice(i, end + 1);
    }
    i = end + 1;
  }
  return { text: chompTrailingNewlines(out), sawExpandable };
}

function isReadonlyCmdlet(tok) {
  return READONLY_CMDLETS.has(tok) || /^get-[a-z0-9]+$/.test(tok);
}

const PIPELINE_SEP_CHARS = new Set([
  "|",
  ";",
  "{",
  "}",
  "(",
  "=",
  "\n",
  " ",
  "\t",
  "\r",
  ",",
  "@",
  ")",
  ">",
  "<",
  "+",
  "*",
]);
const CMD_POS_RESET_CHARS = new Set(["|", ";", "{", "}", "(", "=", "\n"]);

export function isReadonlyCmdletPipeline(cmd) {
  const { text, sawExpandable } = walkQuotedSpans(cmd, "opaque");
  if (sawExpandable) return false;
  const lc = text.toLowerCase();
  if (/[`[&]|<#| --%|--%|::/.test(lc) || /\.[a-z0-9_]*\(/.test(lc) || lc.length > 4096) {
    return false;
  }
  let tok = "";
  let cmdpos = true;
  const padded = `${lc}\n`;
  for (const ch of padded) {
    if (!PIPELINE_SEP_CHARS.has(ch)) {
      tok += ch;
      continue;
    }
    if (tok) {
      const skip =
        tok.startsWith("$") || tok.startsWith("-") || tok === "_q_" || /^[0-9]+$/.test(tok);
      if (!skip && cmdpos && !isReadonlyCmdlet(tok)) return false;
      tok = "";
      cmdpos = false;
    }
    if (CMD_POS_RESET_CHARS.has(ch)) cmdpos = true;
  }
  return true;
}

const isPlainWord = (w) => /^[a-z0-9_.:\\/~*?-]+$/.test(w);

const endsOperands = (token) => token === undefined || token === ";" || token === ")";

function skipOptionValue(tokens, i) {
  if (endsOperands(tokens[i + 1])) return i;
  if (tokens[i + 1] !== "(") return i + 1;
  let depth = 0;
  for (let j = i + 1; j < tokens.length; j++) {
    if (tokens[j] === "(") depth++;
    else if (tokens[j] === ")") depth--;
    if (depth === 0) return j;
  }
  return tokens.length;
}

function readOperand(token) {
  if (!token.startsWith("-")) return { operand: token };
  const [name, ...values] = token.slice(1).split(":");
  const value = values.join(":");
  if (name.startsWith("va")) return { takesNext: !value };
  return value ? { operand: value } : {};
}

function scanPlainOperands(tokens, startIdx) {
  let lit = 0;
  let ok = true;
  for (let i = startIdx; !endsOperands(tokens[i]); i++) {
    const { operand, takesNext } = readOperand(tokens[i]);
    if (operand !== undefined) {
      ok &&= isPlainWord(operand);
      lit++;
    }
    if (takesNext) i = skipOptionValue(tokens, i);
  }
  return { ok, lit };
}

function hasEnvLhsAssignment(tokens, startIdx) {
  let envLhs = false;
  for (let j = startIdx; j < tokens.length; j++) {
    const tok = tokens[j];
    if (tok.includes("$env:")) {
      envLhs = true;
    } else if (tok === "=" || tok === "in") {
      return envLhs;
    } else if (
      !tok.startsWith("$") &&
      !tok.startsWith("[") &&
      tok !== "," &&
      tok !== "(" &&
      tok !== ")"
    ) {
      return false;
    }
  }
  return false;
}

function isEnvBinaryHead(head) {
  return (
    head === "env" ||
    head === "env.exe" ||
    head.endsWith("/env") ||
    head.endsWith("/env.exe") ||
    head.endsWith("\\env") ||
    head.endsWith("\\env.exe")
  );
}

function checkHeadEnvWrite(head, next, tokens, k, state) {
  if (ENV_WRITE_HEADS.has(head) || isEnvBinaryHead(head)) return true;
  if (CD_HEADS.has(head)) {
    const op = scanPlainOperands(tokens, k + 1);
    if (!op.ok || !op.lit) state.dynCd = true;
    return false;
  }
  if (head === "foreach-object" || head === "foreach" || head === "%") {
    return !(next === ";" || next === "(" || (next.startsWith("-") && !next.startsWith("-m")));
  }
  if (ITEM_WRITE_HEADS.has(head)) {
    state.writeHead = true;
    const op = scanPlainOperands(tokens, k + 1);
    return !op.ok || !op.lit;
  }
  return false;
}

function checkEnvWriteToken(tokens, k, state) {
  if (
    (k === 0 || tokens[k - 1] === ";" || tokens[k - 1] === "(") &&
    hasEnvLhsAssignment(tokens, k)
  ) {
    return true;
  }
  let head = tokens[k];
  if (head !== "_q_" && /^[a-z0-9_.:\\/~*?-]*_q_[a-z0-9_.:\\/~*?-]*$/.test(head)) return true;
  const modMatch = /^[a-z0-9_.]+\\([a-z-]+)$/.exec(head);
  if (modMatch) head = modMatch[1];
  return checkHeadEnvWrite(head, tokens[k + 1] ?? ";", tokens, k, state);
}

export function callTargetIsBareComputed(cmd) {
  const lc = cmd.replaceAll("`", "").toLowerCase();
  return /(^|[\s;{}()|&=])[.&]\s*[$(]/.test(lc);
}

export function callTargetIsBareSubexpression(cmd) {
  const lc = cmd.replaceAll("`", "").toLowerCase();
  return /(^|[\s;{}()|&=])[.&]\s*\$?\(/.test(lc);
}

export function callTargetIsInterpolatingString(cmd) {
  const lc = cmd.replaceAll("`", "").toLowerCase();
  return /(^|[\s;{}()|&=])[.&]\s*"[^"]*\$/.test(lc);
}

export function hasUnprovableEnvWrite(cmd) {
  const recovered = cmd.replaceAll("`", "");
  const lc = recovered.toLowerCase();
  if (/\$\{?env:[^\s=]+\s*(?:(?:\?\?|[-+*/%])?=)/.test(lc)) return true;
  if (callTargetIsBareComputed(recovered)) return true;
  const opqRes = walkQuotedSpans(recovered, "opaque");
  if (opqRes.sawExpandable && lc.includes("$(")) return true;
  const opaque = opqRes.text.toLowerCase();
  for (const s of [lc, opaque]) {
    const stripped = s.replaceAll("${env:", "").replaceAll("$env:", "");
    if (/(?:env|environment|function|alias):/.test(stripped)) return true;
  }
  if (opaque.includes("::") || opaque.includes("[ref]") || /\.\s*[$a-z0-9_{}:]*\(/.test(opaque)) {
    return true;
  }
  const normalized = opaque
    .replace(/\$\{env:([^}]*)\}/g, "$env:$1")
    .replace(/[;|&{}\n]/g, " ; ")
    .replace(/([(),=])/g, " $1 ");
  const tokens = normalized.trim() ? normalized.trim().split(/\s+/) : [];
  const state = { writeHead: false, dynCd: false };
  for (let k = 0; k < tokens.length; k++) {
    if (checkEnvWriteToken(tokens, k, state)) return true;
  }
  return state.writeHead && state.dynCd;
}

function tokenizeOpaqueForGit(opaque) {
  const toks = [];
  let tok = "";
  for (const ch of opaque) {
    if (/\s/.test(ch) || ch === "=") {
      if (tok) toks.push(tok);
      tok = "";
    } else if (";|&{}(),".includes(ch)) {
      if (tok) toks.push(tok);
      tok = "";
      toks.push(";");
    } else {
      tok += ch;
    }
  }
  if (tok) toks.push(tok);
  return toks;
}

function isInterrogationSubcommand(toks, idx) {
  const sub = toks[idx] ?? "";
  const next = toks[idx + 1] ?? ";";
  if (GIT_INTERROGATION_SUBS.has(sub)) return true;
  if (sub === "remote") {
    if (next === ";" || next === "show" || next === "get-url") return true;
    if (next === "-v" || next === "--verbose") return (toks[idx + 2] ?? ";") === ";";
    return false;
  }
  if (sub === "stash") return next === "list" || next === "show";
  return false;
}

export function hasDynamicInvocation(cmd) {
  const recovered = cmd.replaceAll("`", "");
  const lc = recovered.toLowerCase();
  if (IEX_WORD_RE.test(lc)) return true;
  if (/(^|[\s;{}()|&])[.&]\s*["']/.test(recovered)) return true;
  if (
    !/(^|[\s;{}()|&])\$[A-Za-z_][A-Za-z0-9_]*(?::[A-Za-z_][A-Za-z0-9_]*)?\s*=\s*[.&]\s*["']/.test(
      recovered,
    )
  ) {
    return false;
  }
  const blanked = walkQuotedSpans(recovered, "blank").text;
  return /\$[A-Za-z_][A-Za-z0-9_]*(?::[A-Za-z_][A-Za-z0-9_]*)?\s*=\s*[.&]/.test(blanked);
}

export function hasLauncher(cmd) {
  const lc = cmd.replaceAll("`", "").toLowerCase();
  if (LAUNCHER_RE.test(lc)) return true;
  return LAUNCHER_ASSIGN_RE.test(walkQuotedSpans(lc, "blank").text);
}

function countGitWords(text) {
  let count = 0;
  let rest = text;
  for (let m = GIT_WORD_RE.exec(rest); m; m = GIT_WORD_RE.exec(rest)) {
    count++;
    rest = rest.slice(m.index + m[0].length);
  }
  return count;
}

function isInterrogationCall(toks, gitIdx) {
  let j = gitIdx + 1;
  while (toks[j] === "-C" || GIT_INTERROGATION_GLOBAL_FLAGS.has(toks[j])) {
    if (toks[j] === "-C" && (toks[j + 1] ?? ";") === ";") return false;
    j += toks[j] === "-C" ? 2 : 1;
  }
  return isInterrogationSubcommand(toks, j);
}

export function isGitInterrogationOnly(cmd) {
  const recovered = cmd.replaceAll("`", "");
  if (
    hasUnprovableEnvWrite(cmd) ||
    hasDynamicInvocation(cmd) ||
    hasLauncher(cmd) ||
    callTargetIsInterpolatingString(recovered)
  ) {
    return false;
  }
  const nProbe = countGitWords(recovered.toLowerCase());
  if (nProbe === 0) return false;
  const toks = tokenizeOpaqueForGit(walkQuotedSpans(recovered, "opaque").text);
  const calls = [...toks.keys()].filter((k) =>
    /(^|[/\\:])git(?:\.exe)?$/.test(toks[k].toLowerCase()),
  );
  return calls.length === nProbe && calls.every((k) => isInterrogationCall(toks, k));
}
