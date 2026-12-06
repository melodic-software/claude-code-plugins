import process from "node:process";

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
const STALE_VAR_BUILTINS = new Set(["eval", "source", ".", "trap"]);
const NICE_VALUE_OPTS = new Set(["-n", "--adjustment"]);
const TIMEOUT_VALUE_OPTS = new Set(["-s", "--signal", "-k", "--kill-after"]);
const PASSTHROUGH_WRAPPERS = new Set(["command", "exec", "builtin", "eval", "!"]);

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

export function createShellVarState() {
  return { vars: new Map(), tainted: new Set(), allTainted: false, stale: false };
}

function extractAssignTarget(word) {
  const eq = word.indexOf("=");
  const rawName = eq >= 0 ? word.slice(0, eq) : word;
  const m = /^([A-Za-z_][A-Za-z0-9_]*)(\[[^\]]*\])?(\+?)$/.exec(rawName);
  if (!m) return null;
  return {
    name: m[1],
    indexed: Boolean(m[2]),
    append: Boolean(m[3]),
    hasValue: eq >= 0,
    val: eq >= 0 ? word.slice(eq + 1) : "",
  };
}

function hasUnsafeDeclFlags(first, args) {
  if (first === "local") return true;
  for (const tok of args) {
    if (tok === "--") break;
    if (tok.startsWith("-") || tok.startsWith("+")) {
      if (!/^-[gxr]+$/.test(tok)) return true;
    } else {
      break;
    }
  }
  return false;
}

function recordAssignWord(state, word, proven) {
  const parsed = extractAssignTarget(word);
  if (!parsed) return;
  const { name, indexed, append, hasValue, val } = parsed;
  const unsafe =
    !proven ||
    !hasValue ||
    indexed ||
    append ||
    state.allTainted ||
    state.tainted.has(name) ||
    /[$`(]/.test(val) ||
    (state.vars.has(name) && state.vars.get(name) !== val);
  state.vars.set(name, unsafe ? "$" : val);
}

export function preTaintNonLinearVars(state, segments, segmentMeta) {
  if (!state || !Array.isArray(segments) || !Array.isArray(segmentMeta)) return;
  for (let i = 0; i < segments.length; i += 1) {
    if (!segmentMeta[i]?.nonLinear) continue;
    const words = segments[i] ?? [];
    const first = words[0] ?? "";
    if (STALE_VAR_BUILTINS.has(first)) {
      state.allTainted = true;
      return;
    }
    if (KILL_VAR_BUILTINS.has(first)) {
      for (const a of words.slice(1)) {
        if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(a)) state.tainted.add(a);
      }
      continue;
    }
    const assignWords = /^[A-Za-z_][^=]*=/.test(first)
      ? words.every((w) => /^[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=/.test(w))
        ? words
        : null
      : DECL_VAR_BUILTINS.has(first)
        ? words.slice(1)
        : null;
    if (!assignWords) continue;
    for (const a of assignWords) {
      const parsed = extractAssignTarget(a);
      if (parsed) state.tainted.add(parsed.name);
    }
  }
}

export function noteShellVars(state, words, segMeta) {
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
  let proven = Boolean(segMeta?.provenAssign);
  if (/^[A-Za-z_][^=]*=/.test(first)) {
    if (!words.every((w) => /^[A-Za-z_][A-Za-z0-9_]*(\[[^\]]*\])?\+?=/.test(w))) return;
    assignWords = words;
  } else if (DECL_VAR_BUILTINS.has(first)) {
    assignWords = words.slice(1);
    if (hasUnsafeDeclFlags(first, assignWords)) proven = false;
  }
  if (!assignWords) return;
  for (const a of assignWords) recordAssignWord(state, a, proven);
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
    if (i + 1 < words.length) {
      state.envSlot = recordWrapperChdir(wrapperDirs, state.envSlot, words[i + 1]);
    }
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
  const m = /^\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))$/.exec(tok);
  if (!m) return null;
  const val = lookupProvenLiteralVar(m[1] || m[2], varState);
  if (val === null) return null;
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

function resolveGitIndex(inputWords, varState, platform, frozen = false, segMeta = null) {
  if (!frozen && varState) noteShellVars(varState, inputWords, segMeta);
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
      if (splicedRes) {
        return { ...splicedRes, wrapperDirs: [...wrapperDirs, ...splicedRes.wrapperDirs] };
      }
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

const DYNAMIC_SHELL_EXPANSION_RE =
  /\$(?:\{[^}]*\}|[A-Za-z_][A-Za-z0-9_]*|[0-9@*#?$!-]|\()|`/;

export function hasDynamicShellExpansion(tok) {
  return DYNAMIC_SHELL_EXPANSION_RE.test(String(tok ?? ""));
}

function lookupProvenLiteralVar(varName, varState) {
  if (!varState || varState.stale || varState.allTainted || varState.vars.has("IFS")) return null;
  if (varState.tainted?.has(varName)) return null;
  if (RESERVED_SHELL_VARS.has(varName) || varName.startsWith("BASH")) return null;
  const val = varState.vars.get(varName);
  if (val === undefined || val === "$") return null;
  return val;
}

function materializeGitArgs(words, gi, varState) {
  if (!varState || varState.stale || varState.allTainted || varState.vars.has("IFS")) return words;
  const out = words.slice(0, gi + 1);
  for (let i = gi + 1; i < words.length; i += 1) {
    const tok = words[i];
    const whole = /^\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))$/.exec(tok);
    if (whole) {
      const val = lookupProvenLiteralVar(whole[1] || whole[2], varState);
      if (val !== null) {
        const split = val.trim() ? val.trim().split(/[ \t\n]+/) : [];
        out.push(...split);
        continue;
      }
    }
    if (tok.includes("$") && !tok.includes("$(") && !tok.includes("`")) {
      const replaced = tok.replace(
        /\$(?:\{([A-Za-z_][A-Za-z0-9_]*)\}|([A-Za-z_][A-Za-z0-9_]*))/g,
        (match, braced, bare) => {
          const val = lookupProvenLiteralVar(braced || bare, varState);
          return val !== null ? val : match;
        },
      );
      out.push(replaced);
      continue;
    }
    out.push(tok);
  }
  return out;
}

export function resolveGitInvocation(words, varState, platform = process.platform, segMeta = null) {
  const resolved = resolveGitIndex(words, varState, platform, false, segMeta);
  if (!resolved) return null;
  const materializedWords = materializeGitArgs(resolved.words, resolved.gi, varState);
  const subInfo = resolveGitSubcommand(resolved.gi, materializedWords);
  if (!subInfo) return null;
  const alias = resolveGitAliasExpansion(subInfo.sub, subInfo.configEntries);
  return {
    gi: resolved.gi,
    words: materializedWords,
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
