import { decodeAnsiC } from "./shell-parse.mjs";

const MAX_TEXT = 16384;
const MAX_STRINGS = 32;
const STDIN_PATHS = new Set(["/dev/stdin", "/dev/fd/0", "/proc/self/fd/0"]);
const SINK_RE = /\|([\s\S]*[^A-Za-z0-9_])?(sh|bash|zsh|dash|ksh|mksh|source|\.)([^A-Za-z0-9_]|$)/;
const ASSIGN_RE = /^([A-Za-z_][A-Za-z0-9_]*)(\+?)=([\s\S]*)$/;
const DECLARERS = new Set(["export", "declare", "typeset", "readonly", "local"]);
const SHELLS = new Set(["bash", "sh", "zsh", "dash", "ksh", "mksh"]);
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

function formatPrintf(format, args) {
  const pieces = format.split(/(%[sb%])/);
  const takesArg = pieces.some((p) => p === "%s" || p === "%b");
  let out = "";
  let next = 0;
  do {
    for (const p of pieces) {
      if (p === "%%") out += "%";
      else if (p === "%s") out += args[next++] ?? "";
      else if (p === "%b") out += decodeEscapes(args[next++] ?? "");
      else out += decodeAnsiC(p);
    }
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
  for (; i < words.length && words[i].startsWith("-"); i += 1) {
    const w = words[i];
    if (w === "-" || w === "--") {
      i += 1;
      break;
    }
    if (!/^-[A-Za-z]+[0-9]*$/.test(w)) break;
    if (/[vszS]/.test(w)) return null;
    if (w.includes("f")) return printedPrintf(["--", ...words.slice(i + 1)]);
    if (/[lNcCaA]/.test(w)) joiner = "\n";
    if (/[uCx]$/.test(w) && i + 1 < words.length) i += 1;
  }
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
  return read ? { ...raw, text: `${raw.text}\n${read.text}` } : raw;
}

export function unwrapLaunchers(words) {
  let i = 0;
  while (i < words.length) {
    if (/^[A-Za-z_][A-Za-z0-9_]*=/.test(words[i])) {
      i += 1;
      continue;
    }
    const base = basename(words[i]);
    if (SKIPPED_WORD_RE.test(base)) {
      i += 1;
    } else if (base === "command") {
      let j = i + 1;
      while (j < words.length && words[j].startsWith("-")) {
        if (/^-[A-Za-z]*[vV][A-Za-z]*$/.test(words[j])) return words.slice(i);
        j += 1;
        if (words[j - 1] === "--") break;
      }
      i = j;
    } else if (LAUNCHERS.has(base)) {
      for (i += 1; i < words.length; i += 1) {
        if (words[i] === "--") {
          i += 1;
          break;
        }
        if (LAUNCHER_VALUE_OPTS[base]?.has(words[i])) i += 1;
        else if (
          !words[i].startsWith("-") &&
          !(base === "timeout" && /^[0-9]+(\.[0-9]+)?[smhd]?$/.test(words[i]))
        ) {
          break;
        }
      }
    } else {
      break;
    }
  }
  return words.slice(i);
}

export function shellReadsStdin(words) {
  if (words.length === 0) return false;
  const base = words[0]
    .replace(/^.*\//s, "")
    .toLowerCase()
    .replace(/\.exe$/, "");
  if (base === "source" || base === ".") return STDIN_PATHS.has(words[1]);
  if (!SHELLS.has(base)) return false;
  let i = 1;
  for (; i < words.length; i += 1) {
    const w = words[i];
    if (w === "--" || w === "-") {
      i += 1;
      break;
    }
    if (["-o", "+o", "-O", "+O", "--rcfile", "--init-file"].includes(w)) {
      i += 1;
    } else if (/^[-+]./s.test(w)) {
      if (/^-[A-Za-z]+$/.test(w)) {
        if (w.includes("c")) return false;
        if (w.includes("s")) return true;
      }
    } else {
      break;
    }
  }
  return i >= words.length || STDIN_PATHS.has(words[i]);
}

function nodeCode(words) {
  const code = [];
  for (let k = 1; k < words.length; k += 1) {
    const w = words[k];
    if (w === "-") break;
    if (w === "--") return { code, stdin: code.length === 0 && k + 1 >= words.length };
    if (/^(-e|-p|-pe|-ep|--eval|--print)$/.test(w)) code.push(words[++k] ?? "");
    else if (/^--(eval|print)=/.test(w)) code.push(w.slice(w.indexOf("=") + 1));
    else if (w === "-r" || w === "-C" || LONG_VALUE_OPTS.js.has(w)) k += 1;
    else if (!w.startsWith("-")) {
      return { code, stdin: code.length === 0 && w === "/dev/stdin" };
    }
  }
  return { code, stdin: code.length === 0 };
}

function clusterCode(lang, words) {
  const code = [];
  for (let k = 1; k < words.length; k += 1) {
    const w = words[k];
    if (w === "-") break;
    if (w === "--") return { code, stdin: code.length === 0 && k + 1 >= words.length };
    if (!w.startsWith("-")) return { code, stdin: code.length === 0 && w === "/dev/stdin" };
    if (w.startsWith("--")) {
      if (LONG_VALUE_OPTS[lang].has(w)) k += 1;
      continue;
    }
    for (let j = 1; j < w.length; j += 1) {
      const rest = w.slice(j + 1);
      if (CODE_FLAGS[lang].includes(w[j])) {
        code.push(rest || (words[++k] ?? ""));
        if (lang === "py") return { code, stdin: false };
        break;
      }
      if (lang === "py" && w[j] === "m") return { code, stdin: false };
      if (VALUE_FLAGS[lang].includes(w[j])) {
        if (!rest) k += 1;
        break;
      }
      if (REST_FLAGS[lang].includes(w[j])) break;
      if (lang === "pl" && /[l0]/.test(w[j])) j += /^(x[0-9A-Fa-f]*|[0-7]*)/.exec(rest)[0].length;
    }
  }
  return { code, stdin: code.length === 0 };
}

const stdinRedirect = (redirs) =>
  redirs.filter((r) => r.op.startsWith("<") && (r.fd || "0") === "0").at(-1) ?? null;

const isHeredoc = (redir) => redir?.op === "<<" || redir?.op === "<<-";

export const readsRedirectedStdin = (redirs) => stdinRedirect(redirs) !== null;

export function printedOutput(words, redirs, vars) {
  if (words.length === 0) return null;
  if (redirs.some((r) => r.op.startsWith(">") && (r.fd || "1") === "1")) return null;
  const head = basename(words[0]);
  const stdin = stdinRedirect(redirs);
  if (head === "echo" || head === "print" || head === "printf") {
    return printedFeed(head, words.slice(1), vars);
  }
  if (head === "cat") {
    if (words.slice(1).some((w) => w !== "-")) return null;
    if (isHeredoc(stdin)) return { heredoc: "sh" };
    return stdin?.op === "<<<" ? { text: stdin.text } : null;
  }
  const lang = INTERPRETERS.find(([re]) => re.test(head))?.[1];
  if (!lang) return null;
  const run = lang === "js" ? nodeCode(words) : clusterCode(lang, words);
  if (run.stdin && isHeredoc(stdin)) return { heredoc: lang };
  if (run.stdin && stdin?.op === "<<<") run.code.push(stdin.text);
  return run.code.length > 0 ? { lang, code: run.code.join("\n") } : null;
}

function readUntil(code, from, close) {
  let i = from;
  while (i < code.length && !code.startsWith(close, i)) i += code[i] === "\\" ? 2 : 1;
  return { raw: code.slice(from, i), next: i + close.length };
}

function openString(lang, code, at) {
  const ch = code[at];
  const before = code.slice(Math.max(0, at - 3), at);
  if (lang === "py" && (ch === "'" || ch === '"')) {
    const prefix = /(?:^|[^A-Za-z0-9_])([rRbBuUfF]{1,2})$/.exec(before)?.[1] ?? "";
    const triple = ch.repeat(3);
    const close = code.startsWith(triple, at) ? triple : ch;
    return { close, from: at + close.length, raw: /r/i.test(prefix), braces: /f/i.test(prefix) };
  }
  if (ch === "'" || ch === '"' || (ch === "`" && lang !== "py")) return { close: ch, from: at + 1 };
  const quoted =
    lang === "rb" && ch === "%"
      ? /^%[xqQwWiI]?([([{<])/.exec(code.slice(at, at + 3))
      : lang === "pl" && ch === "q" && !/[A-Za-z0-9_$@%&>:]$/.test(before)
        ? /^q[qwx]?([([{</|!~])/.exec(code.slice(at, at + 3))
        : null;
  if (!quoted) return null;
  return { close: CLOSING[quoted[1]] ?? quoted[1], from: at + quoted[0].length };
}

export function programStrings(lang, code) {
  const strings = [];
  let i = 0;
  while (i < code.length) {
    const lineComment =
      lang === "js" ? code.startsWith("//", i) : code[i] === "#" && !(lang === "pl" && code[i - 1] === "$");
    if (lineComment) {
      const end = code.indexOf("\n", i);
      i = end < 0 ? code.length : end + 1;
      continue;
    }
    if (lang === "js" && code.startsWith("/*", i)) {
      const end = code.indexOf("*/", i + 2);
      i = end < 0 ? code.length : end + 2;
      continue;
    }
    const open = openString(lang, code, i);
    if (!open) {
      i += 1;
      continue;
    }
    const { raw, next } = readUntil(code, open.from, open.close);
    let value = open.raw ? raw : decodeEscapes(raw.replaceAll("\\\n", ""));
    if (open.braces) value = value.replaceAll("{", "${");
    strings.push(value);
    i = next;
  }
  return strings;
}

export function judgeProgramStrings(lang, code, { wanted, parses, judge }) {
  let seen = 0;
  for (const value of programStrings(lang, code)) {
    if (!/\s/.test(value) || !wanted(value)) continue;
    seen += 1;
    if (seen > MAX_STRINGS) return false;
    if (parses(value)) {
      judge(value);
      continue;
    }
    if (!value.includes("\n")) continue;
    for (const line of value.split("\n").filter(wanted)) {
      seen += 1;
      if (seen > MAX_STRINGS) return false;
      if (parses(line)) judge(line);
    }
  }
  return true;
}
