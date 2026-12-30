import {
  callTargetIsBareSubexpression,
  callTargetIsInterpolatingString,
  chompTrailingNewlines,
  GIT_WORD_RE,
  hasDynamicInvocation,
  hasLauncher,
  IEX_WORD_RE,
  isGitInterrogationOnly,
  isReadonlyCmdletPipeline,
  LAUNCHER_PATTERN,
  walkQuotedSpans,
} from "./ps-env-check.mjs";

const PS_HERESTRING_PLACEHOLDER = "__GUARDRAILS_PS_HERESTRING__";
const TOKEN_SEPARATING_SPACES_RE =
  /[\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]/g;
const LAUNCHER_COMPUTED_RE = new RegExp(
  String.raw`(^|[\s;|&(=])${LAUNCHER_PATTERN}\s+(?:-[a-z]+\s+)?[($]`,
);
const LAUNCHER_START_RE = new RegExp(`^${LAUNCHER_PATTERN}(?:[^a-z0-9_-]|$)`);
const UNTRUSTED_TRIGGERS = new Set([
  "herestring-comment-char",
  "herestring-opener-untrusted",
  "herestring-comment-span",
  "herestring-orphan-closer",
  "bare-cr",
]);

export const PS_SINK_BUDGET_MESSAGE =
  "BLOCKED: this PowerShell command is still unparsable after five allowed sink shapes were set aside, and could reach git. No allow token clears this; split it into smaller commands.";

function hasBareCr(s) {
  return s.replaceAll("\r\n", "").includes("\r");
}

function payloadHasBareCr(rawPayload) {
  if (!rawPayload) return false;
  if (hasBareCr(rawPayload)) return true;
  if (!rawPayload.includes("\\r")) return false;
  let rest = rawPayload.replaceAll("\\\\", "");
  while (rest.includes("\\r")) {
    rest = rest.slice(rest.indexOf("\\r") + 2);
    if (!rest.startsWith("\\n")) return true;
  }
  return false;
}

function lineConfirmsHerestringOpener(line) {
  const stripped = line.replace(/'[^']*'/g, "").replace(/"(?:[^"\\]|\\.)*"/g, "");
  return stripped.endsWith("@'") || stripped.endsWith('@"');
}

function readHerestrings(text) {
  const items = [];
  let open = null;
  for (const rawLine of text.split("\n")) {
    const line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
    if (open && line.startsWith(`${open.quote}@`)) {
      open.tail = line.slice(2);
      open = null;
    } else if (open) {
      open.body.push(line);
    } else if (lineConfirmsHerestringOpener(line)) {
      open = { line, prefix: line.slice(0, -2), quote: line.slice(-1), body: [], tail: "" };
      items.push(open);
    } else {
      items.push({ line });
    }
  }
  return { items, open };
}

const joinHerestrings = (items, placeholder) =>
  items
    .map(({ line, prefix, quote, tail }) => (quote ? `${prefix}${placeholder}${tail}` : line))
    .join("\n");

function untrustedOpener(prefix, sawBlockComment) {
  if (prefix.includes("#")) return "herestring-comment-char";
  if (/['"\\`]/.test(prefix)) return "herestring-opener-untrusted";
  return sawBlockComment ? "herestring-comment-span" : "";
}

function findUntrustedLine(items) {
  let sawBlockComment = false;
  for (const { line, prefix, quote } of items) {
    if (/^(?:'@|"@)/.test(line)) return "herestring-orphan-closer";
    sawBlockComment ||= line.includes("<#");
    const reason = quote ? untrustedOpener(prefix, sawBlockComment) : "";
    if (reason) return reason;
  }
  return "";
}

function blankHerestrings(cmd, rawPayload = "") {
  const normalized = String(cmd ?? "").replace(TOKEN_SEPARATING_SPACES_RE, " ");
  const { items, open } = readHerestrings(normalized);
  const bareCr = hasBareCr(cmd) || payloadHasBareCr(rawPayload);
  const untrustedReason = bareCr ? "bare-cr" : findUntrustedLine(items);
  const expandable = open ? [] : items.filter((item) => item.quote === '"');
  return {
    blanked: open ? normalized : joinHerestrings(items, PS_HERESTRING_PLACEHOLDER),
    unbalanced: open !== null,
    quote: open?.quote ?? "",
    expandable: expandable.length > 0,
    expandableSubexpr: expandable.some(({ body }) => body.some((line) => line.includes("$("))),
    untrusted: untrustedReason !== "",
    untrustedReason,
  };
}

function hasSpecialConstructs(scan) {
  return scan.includes("`") || scan.includes("--%") || /[(){}]/.test(scan);
}

function mightInvokeGit(cmd) {
  const recovered = cmd.replaceAll("`", "");
  const lc = recovered.toLowerCase();
  if (GIT_WORD_RE.test(lc)) {
    if (!isReadonlyCmdletPipeline(cmd)) return true;
    const narrowed = walkQuotedSpans(lc, "cmpoperand").text;
    if (GIT_WORD_RE.test(narrowed)) return true;
  }
  if (IEX_WORD_RE.test(lc)) return true;
  if (callTargetIsBareSubexpression(recovered) || callTargetIsInterpolatingString(recovered)) {
    return true;
  }
  return LAUNCHER_COMPUTED_RE.test(lc);
}

function skipDoubleQuote(cmd, idx) {
  let i = idx + 1;
  while (i < cmd.length) {
    if (cmd[i] === "`") {
      i += 2;
      continue;
    }
    if (cmd[i] === '"') return i + 1;
    i++;
  }
  return cmd.length;
}

function skipSingleQuote(cmd, idx) {
  const next = cmd.indexOf("'", idx + 1);
  return next >= 0 ? next + 1 : cmd.length;
}

function skipQuoted(cmd, idx) {
  return cmd[idx] === "'" ? skipSingleQuote(cmd, idx) : skipDoubleQuote(cmd, idx);
}

const isQuote = (c) => c === "'" || c === '"';

const isStatementEnd = (cmd, i) =>
  ";\n|".includes(cmd[i]) || (cmd[i] === "&" && cmd[i + 1] === "&");

function skipStatementTail(cmd, idx) {
  let i = idx;
  let depth = 0;
  while (i < cmd.length) {
    if (depth === 0 && isQuote(cmd[i])) {
      i = skipQuoted(cmd, i);
      continue;
    }
    if (depth === 0 && isStatementEnd(cmd, i)) return i;
    if ("{(".includes(cmd[i])) depth++;
    else if ("})".includes(cmd[i])) depth = Math.max(0, depth - 1);
    i++;
  }
  return cmd.length;
}

function stepBashReadyOp(cmd, i, state) {
  const c = cmd[i];
  if (c === ";" || c === "\n") {
    state.out += c === ";" && !state.word ? " " : c;
    state.word = false;
    return i + 1;
  }
  if ((c === "&" || c === "|") && cmd[i + 1] === c) {
    state.out += c + c;
    state.word = false;
    return i + 2;
  }
  state.out += c === "&" && !state.word ? " " : c;
  state.word = false;
  return i + 1;
}

function endOfUnreadText(cmd, i, out) {
  if (isQuote(cmd[i])) return skipQuoted(cmd, i);
  if (cmd[i] !== "#" || (out && !/[\s;|&]$/.test(out))) return i;
  const nl = cmd.indexOf("\n", i);
  return nl < 0 ? cmd.length : nl;
}

function toBashReady(cmd) {
  const state = { out: "", word: false };
  let i = 0;
  while (i < cmd.length) {
    const c = cmd[i];
    const end = endOfUnreadText(cmd, i, state.out);
    if (end > i) {
      state.out += cmd.slice(i, end);
      state.word ||= isQuote(c);
      i = end;
    } else if (";\n&|".includes(c)) {
      i = stepBashReadyOp(cmd, i, state);
    } else {
      state.word ||= !/\s/.test(c);
      state.out += c;
      i++;
    }
  }
  return state.out;
}

function reduceSafePsCommand(blanked) {
  const reduced = blanked
    .replaceAll("\\", "/")
    .replace(/git\.exe/gi, "git")
    .replace(
      /\$[A-Za-z_][A-Za-z0-9_]*(?::[A-Za-z_][A-Za-z0-9_]*)?\s*(?:\+=|-=|\*=|\/=|%=|=)\s*/g,
      " ",
    );
  return toBashReady(chompTrailingNewlines(reduced));
}

function findTrigger(hs) {
  if (hs.unbalanced) return "herestring-unbalanced";
  if (hasSpecialConstructs(walkQuotedSpans(hs.blanked, "blank").text)) return "special-construct";
  if (hasDynamicInvocation(hs.blanked)) return "dynamic-invocation";
  if (hasLauncher(hs.blanked)) return "launcher";
  return hs.expandableSubexpr ? "herestring-subexpr" : "";
}

function triggerCannotReachGit(hs, trigger) {
  if (hs.untrusted || hs.expandable) return false;
  if (!mightInvokeGit(hs.blanked)) return true;
  return trigger === "special-construct" && isGitInterrogationOnly(hs.blanked);
}

export function classifyPowerShellGitCommand(cmd, options = {}) {
  const hs = blankHerestrings(cmd, options.rawPayload ?? "");
  const trigger = findTrigger(hs) || hs.untrustedReason;
  if (!trigger) {
    return {
      status: "parse",
      safeCommand: reduceSafePsCommand(hs.blanked),
      trigger: "",
      herestringQuote: "",
      untrusted: false,
      untrustedReason: "",
    };
  }
  return {
    status: triggerCannotReachGit(hs, trigger) ? "skip" : "block",
    safeCommand: cmd,
    trigger,
    herestringQuote: hs.quote,
    untrusted: hs.untrusted,
    untrustedReason: hs.untrustedReason,
  };
}

function findDynamicBlankStart(cmd, i) {
  const word = /^(?:iex|invoke-expression)(?![a-z0-9_-])/.exec(cmd.slice(i, i + 32).toLowerCase());
  if (word) return i + word[0].length;
  return /^[&.]\s*['"]/.test(cmd.slice(i)) ? i : -1;
}

function findCommandStatementBlankStart(cmd, i, kind) {
  if (i > 0 && !/[\s;|&{}()]/.test(cmd[i - 1])) return -1;
  if (kind === "dynamic") return findDynamicBlankStart(cmd, i);
  return LAUNCHER_START_RE.test(cmd.slice(i, i + 32).toLowerCase()) ? i : -1;
}

function blankCommandStatements(cmd, kind) {
  let i = 0;
  let out = "";
  while (i < cmd.length) {
    const c = cmd[i];
    if (isQuote(c)) {
      const end = skipQuoted(cmd, i);
      out += cmd.slice(i, end);
      i = end;
      continue;
    }
    const blankFrom = findCommandStatementBlankStart(cmd, i, kind);
    if (blankFrom >= 0) {
      i = skipStatementTail(cmd, blankFrom);
      out += " ";
      continue;
    }
    out += c;
    i++;
  }
  return out;
}

function skipBalancedGroup(cmd, startIdx) {
  const open = cmd[startIdx];
  const close = open === "{" ? "}" : ")";
  let depth = 1;
  let i = startIdx + 1;
  while (i < cmd.length && depth > 0) {
    const c = cmd[i];
    if (isQuote(c)) i = skipQuoted(cmd, i);
    else if (c === "`") i += 2;
    else {
      if (c === open) depth++;
      else if (c === close) depth--;
      i++;
    }
  }
  return i;
}

function blankSpecialConstructRegions(cmd) {
  let i = 0;
  let out = "";
  while (i < cmd.length) {
    const c = cmd[i];
    if (isQuote(c)) {
      const end = skipQuoted(cmd, i);
      out += cmd.slice(i, end);
      i = end;
    } else if (c === "`") {
      i += 2;
      out += " ";
    } else if (cmd.startsWith("--%", i)) {
      i = skipStatementTail(cmd, i);
      out += " ";
    } else if (c === "{" || c === "(") {
      i = skipBalancedGroup(cmd, i);
      out += " ";
    } else {
      out += c;
      i++;
    }
  }
  return out;
}

const blankUnbalancedHerestringTail = (cmd) => joinHerestrings(readHerestrings(cmd).items, "");

export function blankPowerShellSinkOpaqueRegions(cmd, trigger) {
  switch (trigger) {
    case "dynamic-invocation":
      return blankCommandStatements(cmd, "dynamic");
    case "launcher":
      return blankCommandStatements(cmd, "launcher");
    case "special-construct":
      return blankSpecialConstructRegions(cmd);
    case "herestring-unbalanced":
      return blankUnbalancedHerestringTail(cmd);
    case "herestring-subexpr":
      return blankHerestrings(cmd).blanked;
    default:
      return "";
  }
}

const TRIGGER_MESSAGES = {
  "special-construct":
    "Trigger: a construct the guard cannot tokenize (backtick, '--%', subexpression, or {}/() grouping). Rewrite it as flat statements (unroll the loop or grouping, one command per line), or use the Bash tool.",
  "dynamic-invocation":
    "Trigger: a dynamic invocation (iex/Invoke-Expression, or a call '&' / dot-source '.' with a quoted-string target, a constant one included). Drop the iex/'&'/'.' and write the program as a plain command word, or use the Bash tool.",
  launcher:
    "Trigger: a process launcher or nested shell (Start-Process/saps/start, pwsh, powershell, cmd). Run the launched command directly ('git status', not \"pwsh -Command 'git status'\"; for a repo script, 'Set-Location <dir>; & ./<script>.ps1'), or use the Bash tool.",
  "herestring-subexpr":
    "Trigger: an expandable here-string (@\" … \"@) containing '$( … )'. Use a verbatim here-string (@' … '@) or compute the value into a variable first, or use the Bash tool.",
  "herestring-comment-char":
    "Trigger: a here-string opener (@' or @\") on a line that also contains a '#'. Drop the comment or move the opener to a line of its own, or use the Bash tool.",
  "herestring-opener-untrusted":
    "Trigger: a here-string opener (@' or @\") on a line that also contains a quote, backslash, or backtick. Move the opener to a line of its own, or use the Bash tool.",
  "herestring-comment-span":
    "Trigger: a here-string opener (@' or @\") after a '<#' block-comment opener. Close the block comment before the here-string, or use the Bash tool.",
  "herestring-orphan-closer":
    "Trigger: a here-string closer ('@ or \"@) at column zero with no confirmed opener. Write a balanced here-string, or use the Bash tool.",
  "bare-cr":
    "Trigger: a carriage return that is not part of a CRLF pair. Use LF or CRLF line endings, or use the Bash tool.",
};

function formatTriggerLine(trigger, quote) {
  if (trigger === "herestring-unbalanced") {
    const closer =
      quote === "'"
        ? "the '@ terminator"
        : quote === '"'
          ? 'the "@ terminator'
          : "the terminator matching the opener (@' closes with '@, @\" closes with \"@)";
    return `Trigger: an unbalanced here-string. Close it: ${closer} must start at column 0.`;
  }
  return (
    TRIGGER_MESSAGES[trigger] ??
    "Rewrite the command in PowerShell without the unparsable construct, or run it via the Bash tool."
  );
}

export function formatPowerShellUnparsableMessage(trigger, quote) {
  const tokenLine = UNTRUSTED_TRIGGERS.has(trigger)
    ? "No allow token exists for this shape; rewrite it."
    : `False positive: the user adds ps-unparsable-${trigger || "<trigger>"} to block_dangerous_git_allow; it clears block-no-verify too.`;
  return [
    "BLOCKED: this PowerShell command cannot be parsed with confidence and could reach git.",
    formatTriggerLine(trigger, quote),
    tokenLine,
  ].join("\n");
}

function denyPowerShell(suffix, reason) {
  const ruleId = `powershell-unparsable-${suffix}`;
  return { action: "deny", hardStop: { decision: "deny", reason, ruleId, form: ruleId } };
}

function denyUnparsable(trigger, quote) {
  return denyPowerShell(trigger, formatPowerShellUnparsableMessage(trigger, quote));
}

export function preprocessPowerShellCommand(ctx) {
  let command = ctx.command;
  let attempts = 0;
  let res = classifyPowerShellGitCommand(command, { rawPayload: ctx.rawPayload });
  while (res.status === "block") {
    if (res.untrusted) {
      return denyUnparsable(res.untrustedReason || "herestring-comment-char", res.herestringQuote);
    }
    if (attempts > 4) return denyPowerShell("budget-exhausted", PS_SINK_BUDGET_MESSAGE);
    const trigger = res.trigger || "unknown";
    if (!ctx.allowSet.has(`ps-unparsable-${trigger}`)) {
      return denyUnparsable(trigger, res.herestringQuote);
    }
    command = blankPowerShellSinkOpaqueRegions(command, trigger);
    if (!command.trim()) return { action: "allow", command: "" };
    attempts += 1;
    res = classifyPowerShellGitCommand(command);
  }
  if (res.status === "skip") return { action: "allow", command: "" };
  return { action: "parse", command: res.safeCommand };
}
