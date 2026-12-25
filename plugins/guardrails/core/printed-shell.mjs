import { decodeAnsiC } from "./shell-parse.mjs";

const MAX_TEXT = 16384;
const MAX_STRINGS = 32;
const STDIN_PATHS = new Set(["/dev/stdin", "/dev/fd/0", "/proc/self/fd/0"]);
const SINK_RE = /\|([\s\S]*[^A-Za-z0-9_])?(sh|bash|zsh|dash|ksh|mksh|source|\.)([^A-Za-z0-9_]|$)/;
const ASSIGN_RE = /^([A-Za-z_][A-Za-z0-9_]*)(\+?)=([\s\S]*)$/;
const DECLARERS = new Set(["export", "declare", "typeset", "readonly", "local"]);
const SHELLS = new Set(["bash", "sh", "zsh", "dash", "ksh", "mksh"]);
const SHELL_VALUE_OPTS = new Set(["-o", "+o", "-O", "+O", "--rcfile", "--init-file"]);
const SKIPPED_WORD_RE = /^([&!{]|if|while|until|do|then|else|elif)$/;
const LAUNCHERS = new Set([
  ..."builtin time exec nohup sudo doas env nice timeout rtk".split(" "),
]);
const LAUNCHER_VALUE_OPTS = {
  sudo: new Set(
    "-u -g -C -D -h -p -r -t -T -U -R --user --group --close-from --chdir --host --prompt --role --type --command-timeout --other-user --chroot".split(
      " ",
    ),
  ),
  doas: new Set(["-u", "-C"]),
  env: new Set(["-u", "-C", "-S", "--unset", "--chdir", "--split-string"]),
  nice: new Set(["-n", "--adjustment"]),
  timeout: new Set(["-k", "-s", "--kill-after", "--signal"]),
  exec: new Set(["-a"]),
};
const INTERPRETERS = [
  [/^(python([0-9].*)?|py|pypy([0-9].*)?)$/, "py"],
  [/^(node|nodejs)$/, "js"],
  [/^perl([0-9].*)?$/, "pl"],
  [/^ruby([0-9].*)?$/, "rb"],
];
const CODE_FLAGS = { py: "c", pl: "eE", rb: "e" };
const VALUE_FLAGS = { py: "WX", pl: "IMm", rb: "rICE" };
const REST_FLAGS = { py: "", pl: "ixdDCVF", rb: "xiWKTF0" };
const LONG_VALUE_OPTS = {
  py: new Set(["--check-hash-based-pycs"]),
  js: new Set(
    "--require --import --loader --experimental-loader --conditions --input-type --env-file --title".split(
      " ",
    ),
  ),
  pl: new Set(),
  rb: new Set(["--encoding", "--external-encoding", "--internal-encoding"]),
};
const CLOSING = { "(": ")", "[": "]", "{": "}", "<": ">" };

export const PRINTED_TOO_LONG =
  "BLOCKED: the text this command prints into a shell is too long to check. Run the printed commands directly.";

export const mayFeedShell = (text) => SINK_RE.test(text.toLowerCase());

const basename = (word) =>
  word
    .replace(/^.*[/\\]/s, "")
    .toLowerCase()
    .replace(/\.exe$/, "");

export function expandLiterals(vars, text) {
  let out = "";
  let last = 0;
  for (const m of text.matchAll(/\$(?:\{([A-Za-z_]\w*)\}|([A-Za-z_]\w*))/g)) {
    if (out.length > MAX_TEXT) break;
    out += text.slice(last, m.index) + (vars.get(m[1] ?? m[2]) ?? m[0]);
    last = m.index + m[0].length;
  }
  return out + text.slice(last);
}

export function noteLiterals(vars, words) {
  const declared = DECLARERS.has(words[0]);
  const args = declared ? words.slice(1) : words;
  if (!declared && !args.every((w) => ASSIGN_RE.test(w))) return;
  for (const w of args) {
    const m = ASSIGN_RE.exec(w);
    if (!m) continue;
    const value = expandLiterals(vars, m[3]);
    vars.set(m[1], m[2] ? (vars.get(m[1]) ?? "") + value : value);
  }
}

export const decodeEscapes = (text) => decodeAnsiC(text.replace(/\\0([0-7]{1,3})/g, "\\$1"));

function formatPiece(piece, nextArg) {
  if (piece === "%%") return "%";
  if (piece === "%s") return nextArg();
  if (piece === "%b") return decodeEscapes(nextArg());
  return decodeAnsiC(piece);
}

function formatPrintf(format, args) {
  const pieces = format.split(/(%[sb%])/);
  const takesArg = pieces.some((p) => p === "%s" || p === "%b");
  let out = "";
  let next = 0;
  const nextArg = () => args[next++] ?? "";
  do {
    for (const p of pieces) out += formatPiece(p, nextArg);
  } while (takesArg && next < args.length);
  return out;
}

function printedPrintf(words) {
  let args = words;
  if (args[0] === "--") args = args.slice(1);
  else if (args[0]?.startsWith("-")) return null;
  if (args.length === 0 || /%[^sb%]|%$/.test(args[0])) return null;
  if (args[0].length * args.length + args.join(" ").length > MAX_TEXT) return { tooLong: true };
  return { text: formatPrintf(args[0], args.slice(1)) };
}

function printedPrint(words) {
  let i = 0;
  let joiner = " ";
  while (/^-[A-Za-z]+[0-9]*$/.test(words[i] ?? "")) {
    const w = words[i];
    i += 1;
    if (/[vszS]/.test(w)) return null;
    if (w.includes("f")) return printedPrintf(["--", ...words.slice(i)]);
    if (/[lNcCaA]/.test(w)) joiner = "\n";
    if (/[uCx]$/.test(w)) i += 1;
  }
  if (words[i] === "-" || words[i] === "--") i += 1;
  return { text: words.slice(i).join(joiner), escapes: true };
}

function printedText(head, words) {
  if (head === "printf") return printedPrintf(words);
  if (head === "print") return printedPrint(words);
  let i = 0;
  while (i < words.length && /^-[neE]+$/.test(words[i])) i += 1;
  return { text: words.slice(i).join(" "), escapes: true };
}

function printedFeed(head, words, vars) {
  const raw = printedText(head, words);
  const expanded = words.map((w) => expandLiterals(vars, w));
  if (raw?.tooLong || expanded.every((w, i) => w === words[i])) return raw;
  const read = printedText(head, expanded);
  if (!raw || read?.tooLong) return read;
  return read ? { ...raw, expanded: read } : raw;
}

function skipCommandOptions(words, from) {
  let i = from;
  while (words[i]?.startsWith("-")) {
    if (/^-[A-Za-z]*[vV][A-Za-z]*$/.test(words[i])) return null;
    i += 1;
    if (words[i - 1] === "--") break;
  }
  return i;
}

const isLauncherOption = (base, word) =>
  word.startsWith("-") || (base === "timeout" && /^[0-9]+(\.[0-9]+)?[smhd]?$/.test(word));

function skipLauncherOptions(base, words, from) {
  let i = from;
  for (; i < words.length; i += 1) {
    if (words[i] === "--") return i + 1;
    if (LAUNCHER_VALUE_OPTS[base]?.has(words[i])) i += 1;
    else if (!isLauncherOption(base, words[i])) break;
  }
  return i;
}

function skipLauncher(words, at) {
  const base = basename(words[at]);
  if (/^[A-Za-z_][A-Za-z0-9_]*=/.test(words[at]) || SKIPPED_WORD_RE.test(base)) return at + 1;
  if (base === "command") return skipCommandOptions(words, at + 1) ?? at;
  return LAUNCHERS.has(base) ? skipLauncherOptions(base, words, at + 1) : at;
}

export function unwrapLaunchers(words) {
  let i = 0;
  while (i < words.length) {
    const next = skipLauncher(words, i);
    if (next === i) break;
    i = next;
  }
  return words.slice(i);
}

function shellArgsReadStdin(words) {
  let i = 1;
  while (/^[-+]./s.test(words[i] ?? "") && words[i] !== "--") {
    const flags = /^-[A-Za-z]+$/.test(words[i]) ? words[i] : "";
    if (flags.includes("c")) return false;
    if (flags.includes("s")) return true;
    i += SHELL_VALUE_OPTS.has(words[i]) ? 2 : 1;
  }
  if (words[i] === "-" || words[i] === "--") i += 1;
  return i >= words.length || STDIN_PATHS.has(words[i]);
}

export function shellReadsStdin(words) {
  if (words.length === 0) return false;
  const base = words[0]
    .replace(/^.*\//s, "")
    .toLowerCase()
    .replace(/\.exe$/, "");
  if (base === "source" || base === ".") return STDIN_PATHS.has(words[1]);
  return SHELLS.has(base) && shellArgsReadStdin(words);
}

const endsOptions = (word) => word === "-" || word === "--" || !word.startsWith("-");

function programRun(code, words, optionsEnd) {
  const operand = words[optionsEnd] ?? "-";
  const readsStdin =
    operand === "-" ||
    operand === "/dev/stdin" ||
    (operand === "--" && optionsEnd + 1 >= words.length);
  return { code, stdin: code.length === 0 && readsStdin };
}

function nodeCode(words) {
  const code = [];
  let k = 1;
  for (; k < words.length && !endsOptions(words[k]); k += 1) {
    const w = words[k];
    if (/^(-e|-p|-pe|-ep|--eval|--print)$/.test(w)) code.push(words[++k] ?? "");
    else if (/^--(eval|print)=/.test(w)) code.push(w.slice(w.indexOf("=") + 1));
    else if (w === "-r" || w === "-C" || LONG_VALUE_OPTS.js.has(w)) k += 1;
  }
  return programRun(code, words, k);
}

function flagKind(lang, flag) {
  if (CODE_FLAGS[lang].includes(flag)) return "code";
  if (lang === "py" && flag === "m") return "module";
  if (VALUE_FLAGS[lang].includes(flag)) return "value";
  return REST_FLAGS[lang].includes(flag) ? "rest" : "";
}

function readCluster(lang, word) {
  for (let j = 1; j < word.length; j += 1) {
    const kind = flagKind(lang, word[j]);
    const rest = word.slice(j + 1);
    if (kind === "rest") return null;
    if (kind) return { kind, rest };
    if (lang === "pl" && /[l0]/.test(word[j])) j += /^(x[0-9A-Fa-f]*|[0-7]*)/.exec(rest)[0].length;
  }
  return null;
}

function readOption(lang, word) {
  if (!word.startsWith("--")) return readCluster(lang, word);
  return LONG_VALUE_OPTS[lang].has(word) ? { kind: "value", rest: "" } : null;
}

function clusterCode(lang, words) {
  const code = [];
  let k = 1;
  for (; k < words.length && !endsOptions(words[k]); k += 1) {
    const option = readOption(lang, words[k]);
    if (!option) continue;
    if (option.kind === "module") return { code, stdin: false };
    if (option.kind === "code") code.push(option.rest || words[k + 1] || "");
    if (lang === "py" && code.length > 0) break;
    if (!option.rest) k += 1;
  }
  return programRun(code, words, k);
}

const stdinRedirect = (redirs) =>
  redirs.filter((r) => r.op.startsWith("<") && (r.fd || "0") === "0").at(-1) ?? null;

const isHeredoc = (redir) => redir?.op === "<<" || redir?.op === "<<-";

export const readsRedirectedStdin = (redirs) => stdinRedirect(redirs) !== null;

function catOutput(words, stdin) {
  if (words.slice(1).some((w) => w !== "-")) return null;
  if (isHeredoc(stdin)) return { heredoc: "sh" };
  return stdin?.op === "<<<" ? { text: stdin.text } : null;
}

function programOutput(lang, words, stdin) {
  const run = lang === "js" ? nodeCode(words) : clusterCode(lang, words);
  if (run.stdin && isHeredoc(stdin)) return { heredoc: lang };
  if (run.stdin && stdin?.op === "<<<") run.code.push(stdin.text);
  return run.code.length > 0 ? { lang, code: run.code.join("\n") } : null;
}

export function printedOutput(words, redirs, vars) {
  if (words.length === 0) return null;
  if (redirs.some((r) => r.op.startsWith(">") && (r.fd || "1") === "1")) return null;
  const head = basename(words[0]);
  if (head === "echo" || head === "print" || head === "printf") {
    return printedFeed(head, words.slice(1), vars);
  }
  const stdin = stdinRedirect(redirs);
  if (head === "cat") return catOutput(words, stdin);
  const lang = INTERPRETERS.find(([re]) => re.test(head))?.[1];
  return lang ? programOutput(lang, words, stdin) : null;
}

function readUntil(code, from, close) {
  let i = from;
  while (i < code.length && !code.startsWith(close, i)) i += code[i] === "\\" ? 2 : 1;
  return { raw: code.slice(from, i), next: i + close.length };
}

function openPythonString(code, at, before) {
  const quote = code[at];
  const prefix = /(?:^|[^A-Za-z0-9_])([rRbBuUfF]{1,2})$/.exec(before)?.[1] ?? "";
  const triple = quote.repeat(3);
  const close = code.startsWith(triple, at) ? triple : quote;
  return { close, from: at + close.length, raw: /r/i.test(prefix), braces: /f/i.test(prefix) };
}

function quoteOperator(lang, code, at, before) {
  const start = code.slice(at, at + 3);
  if (lang === "rb") return /^%[xqQwWiI]?([([{<])/.exec(start);
  if (lang !== "pl" || /[A-Za-z0-9_$@%&>:]$/.test(before)) return null;
  return /^q[qwx]?([([{</|!~])/.exec(start);
}

function openString(lang, code, at) {
  const ch = code[at];
  const before = code.slice(Math.max(0, at - 3), at);
  const isQuote = ch === "'" || ch === '"';
  if (lang === "py") return isQuote ? openPythonString(code, at, before) : null;
  if (isQuote || ch === "`") return { close: ch, from: at + 1 };
  const quoted = quoteOperator(lang, code, at, before);
  if (!quoted) return null;
  return { close: CLOSING[quoted[1]] ?? quoted[1], from: at + quoted[0].length };
}

function endAfter(code, close, from) {
  const end = code.indexOf(close, from);
  return end < 0 ? code.length : end + close.length;
}

function skipComment(lang, code, at) {
  if (lang === "js") {
    if (code.startsWith("//", at)) return endAfter(code, "\n", at);
    return code.startsWith("/*", at) ? endAfter(code, "*/", at + 2) : at;
  }
  const isComment = code[at] === "#" && !(lang === "pl" && code[at - 1] === "$");
  return isComment ? endAfter(code, "\n", at) : at;
}

function stringValue(open, body) {
  const value = open.raw ? body : decodeEscapes(body.replaceAll("\\\n", ""));
  return open.braces ? value.replaceAll("{", "${") : value;
}

export function programStrings(lang, code) {
  const strings = [];
  let i = 0;
  while (i < code.length) {
    const afterComment = skipComment(lang, code, i);
    if (afterComment > i) {
      i = afterComment;
      continue;
    }
    const open = openString(lang, code, i);
    if (!open) {
      i += 1;
      continue;
    }
    const { raw, next } = readUntil(code, open.from, open.close);
    strings.push(stringValue(open, raw));
    i = next;
  }
  return strings;
}

export function judgeProgramStrings(lang, code, { wanted, parses, judge }) {
  let left = MAX_STRINGS;
  const judgeIfParsed = (text) => {
    left -= 1;
    const parsed = left >= 0 && parses(text);
    if (parsed) judge(text);
    return parsed;
  };
  const texts = programStrings(lang, code).filter((text) => /\s/.test(text) && wanted(text));
  for (const text of texts) {
    if (judgeIfParsed(text) || !text.includes("\n")) continue;
    for (const line of text.split("\n").filter(wanted)) judgeIfParsed(line);
  }
  return left >= 0;
}
