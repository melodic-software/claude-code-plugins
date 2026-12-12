import {
  callTargetIsBareSubexpression,
  callTargetIsInterpolatingString,
  isGitInterrogationOnly,
  isReadonlyCmdletPipeline,
  walkQuotedSpans,
} from "./ps-env-check.mjs";

const PS_HERESTRING_PLACEHOLDER = "__GUARDRAILS_PS_HERESTRING__";
const TOKEN_SEPARATING_SPACES_RE =
  /[\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]/g;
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

function checkHerestringOpenerTrust(prefix, sawBlockComment, markUntrusted) {
  if (prefix.includes("#")) markUntrusted("herestring-comment-char");
  else if (/['"\\`]/.test(prefix)) markUntrusted("herestring-opener-untrusted");
  if (sawBlockComment) markUntrusted("herestring-comment-span");
}

function blankHerestrings(cmd, rawPayload = "") {
  const normalized = String(cmd ?? "").replace(TOKEN_SEPARATING_SPACES_RE, " ");
  const out = [];
  const state = {
    pending: "",
    inHs: false,
    hsQuote: "",
    sawBlockComment: false,
    expandable: false,
    expandableSubexpr: false,
    untrusted: false,
    untrustedReason: "",
  };
  const markUntrusted = (reason) => {
    if (!state.untrusted) {
      state.untrusted = true;
      state.untrustedReason = reason;
    }
  };
  if (hasBareCr(cmd) || payloadHasBareCr(rawPayload)) markUntrusted("bare-cr");

  for (const rawLine of normalized.split("\n")) {
    const line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
    if (state.inHs) {
      if (line.startsWith(`${state.hsQuote}@`)) {
        out.push(`${state.pending}${line.slice(2)}`);
        state.pending = "";
        state.inHs = false;
        state.hsQuote = "";
      } else if (state.hsQuote === '"' && line.includes("$(")) {
        state.expandableSubexpr = true;
      }
      continue;
    }
    if (line.startsWith("'@") || line.startsWith('"@')) markUntrusted("herestring-orphan-closer");
    if (line.includes("<#")) state.sawBlockComment = true;
    if (lineConfirmsHerestringOpener(line)) {
      const prefix = line.slice(0, -2);
      checkHerestringOpenerTrust(prefix, state.sawBlockComment, markUntrusted);
      state.hsQuote = line.slice(-1);
      if (state.hsQuote === '"') state.expandable = true;
      state.pending = `${prefix}${PS_HERESTRING_PLACEHOLDER}`;
      state.inHs = true;
      continue;
    }
    out.push(line);
  }
  if (state.inHs) {
    return {
      blanked: normalized,
      unbalanced: true,
      quote: state.hsQuote,
      expandable: false,
      expandableSubexpr: false,
      untrusted: state.untrusted,
      untrustedReason: state.untrustedReason,
    };
  }
  return {
    blanked: out.join("\n"),
    unbalanced: false,
    quote: "",
    expandable: state.expandable,
    expandableSubexpr: state.expandableSubexpr,
    untrusted: state.untrusted,
    untrustedReason: state.untrustedReason,
  };
}

function hasSpecialConstructs(scan) {
  return scan.includes("`") || scan.includes("--%") || /[(){}]/.test(scan);
}

function hasDynamicInvocation(cmd) {
  const recovered = cmd.replaceAll("`", "");
  const lc = recovered.toLowerCase();
  if (/(^|[^a-z0-9_-])(?:iex|invoke-expression)([^a-z0-9_-]|$)/.test(lc)) return true;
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

function hasLauncher(cmd) {
  const lc = cmd.replaceAll("`", "").toLowerCase();
  if (
    /(^|[\s;|&(])(?:start-process|saps|start|pwsh|powershell|cmd|wsl)(?:\.exe)?(?:\s|$)/.test(lc)
  ) {
    return true;
  }
  const blanked = walkQuotedSpans(lc, "blank").text;
  return /(^|[\s;|&(])\$[a-z_][a-z0-9_]*(?::[a-z_][a-z0-9_]*)?\s*=\s*(?:start-process|saps|start|pwsh|powershell|cmd|wsl)(?:\.exe)?(?:\s|$)/.test(
    blanked,
  );
}

function mightInvokeGit(cmd) {
  const recovered = cmd.replaceAll("`", "");
  const lc = recovered.toLowerCase();
  const gitRe = /(^|[\s;|&(){}"'/\\:=])git(?:\.exe)?([^a-z0-9_/\\]|$)/;
  if (gitRe.test(lc)) {
    if (!isReadonlyCmdletPipeline(cmd)) return true;
    const narrowed = walkQuotedSpans(lc, "cmpoperand").text;
    if (gitRe.test(narrowed)) return true;
  }
  if (/(^|[^a-z0-9_-])(?:iex|invoke-expression)([^a-z0-9_-]|$)/.test(lc)) return true;
  if (callTargetIsBareSubexpression(recovered) || callTargetIsInterpolatingString(recovered)) {
    return true;
  }
  return /(^|[\s;|&(=])(?:start-process|saps|start|pwsh|powershell|cmd|wsl)(?:\.exe)?\s+(?:-[a-z]+\s+)?[($]/.test(
    lc,
  );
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

function skipStatementTail(cmd, idx) {
  let i = idx;
  let depth = 0;
  while (i < cmd.length) {
    const c = cmd[i];
    if (depth === 0) {
      if (c === "'") {
        i = skipSingleQuote(cmd, i);
        continue;
      }
      if (c === '"') {
        i = skipDoubleQuote(cmd, i);
        continue;
      }
      if (c === ";" || c === "\n" || c === "|" || (c === "&" && cmd[i + 1] === "&")) return i;
    }
    if (c === "{" || c === "(") depth++;
    else if ((c === "}" || c === ")") && depth > 0) depth--;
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

function toBashReady(cmd) {
  const state = { out: "", word: false };
  let i = 0;
  while (i < cmd.length) {
    const c = cmd[i];
    if (c === "'" || c === '"') {
      const end = c === "'" ? skipSingleQuote(cmd, i) : skipDoubleQuote(cmd, i);
      state.out += cmd.slice(i, end);
      state.word = true;
      i = end;
    } else if (c === "#" && (!state.out || /[\s;|&]/.test(state.out.slice(-1)))) {
      const nl = cmd.indexOf("\n", i);
      const end = nl < 0 ? cmd.length : nl;
      state.out += cmd.slice(i, end);
      i = end;
    } else if (c === ";" || c === "\n" || c === "&" || c === "|") {
      i = stepBashReadyOp(cmd, i, state);
    } else {
      if (!/\s/.test(c)) state.word = true;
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
    )
    .replace(/(?:\r?\n)+$/, "");
  return toBashReady(reduced);
}

export function classifyPowerShellGitCommand(cmd, options = {}) {
  const sinkScope = options.sinkScope ?? "interrogation-ok";
  const hs = blankHerestrings(cmd, options.rawPayload ?? "");
  const scan = walkQuotedSpans(hs.blanked, "blank").text;
  let trigger = "";
  if (hs.unbalanced) trigger = "herestring-unbalanced";
  else if (hasSpecialConstructs(scan)) trigger = "special-construct";
  else if (hasDynamicInvocation(hs.blanked)) trigger = "dynamic-invocation";
  else if (hasLauncher(hs.blanked)) trigger = "launcher";
  else if (hs.expandableSubexpr) trigger = "herestring-subexpr";

  if (trigger) {
    if (hs.untrusted || hs.expandable) {
      return {
        status: "block",
        safeCommand: cmd,
        trigger,
        herestringQuote: hs.quote,
        untrusted: hs.untrusted,
        untrustedReason: hs.untrustedReason,
      };
    }
    if (!mightInvokeGit(hs.blanked)) {
      return {
        status: "skip",
        safeCommand: cmd,
        trigger,
        herestringQuote: hs.quote,
        untrusted: false,
        untrustedReason: "",
      };
    }
    if (
      sinkScope === "interrogation-ok" &&
      trigger === "special-construct" &&
      isGitInterrogationOnly(hs.blanked, hasDynamicInvocation, hasLauncher)
    ) {
      return {
        status: "skip",
        safeCommand: cmd,
        trigger,
        herestringQuote: hs.quote,
        untrusted: false,
        untrustedReason: "",
      };
    }
    return {
      status: "block",
      safeCommand: cmd,
      trigger,
      herestringQuote: hs.quote,
      untrusted: false,
      untrustedReason: "",
    };
  }
  if (hs.untrusted) {
    return {
      status: "block",
      safeCommand: cmd,
      trigger: hs.untrustedReason || "herestring-comment-char",
      herestringQuote: hs.quote,
      untrusted: true,
      untrustedReason: hs.untrustedReason,
    };
  }
  return {
    status: "parse",
    safeCommand: reduceSafePsCommand(hs.blanked),
    trigger: "",
    herestringQuote: "",
    untrusted: false,
    untrustedReason: "",
  };
}

function findCommandStatementBlankStart(cmd, i, kind) {
  if (i > 0 && !/[\s;|&{}()]/.test(cmd[i - 1])) return -1;
  const lc = cmd.slice(i).toLowerCase();
  if (kind === "dynamic") {
    if (/^(?:iex|invoke-expression)(?:[^a-z0-9_-]|$)/.test(lc)) {
      return i + (lc.startsWith("iex") ? 3 : 18);
    }
    if (cmd[i] === "&" || cmd[i] === ".") {
      let j = i + 1;
      while (j < cmd.length && /\s/.test(cmd[j])) j++;
      if (j < cmd.length && (cmd[j] === "'" || cmd[j] === '"')) return i;
    }
  } else if (kind === "launcher") {
    if (
      /^(?:start-process|saps|start|pwsh|powershell|cmd|wsl)(?:\.exe)?(?:[^a-z0-9_-]|$)/.test(lc)
    ) {
      return i;
    }
  }
  return -1;
}

function blankCommandStatements(cmd, kind) {
  let i = 0;
  let out = "";
  while (i < cmd.length) {
    const c = cmd[i];
    if (c === "'" || c === '"') {
      const end = c === "'" ? skipSingleQuote(cmd, i) : skipDoubleQuote(cmd, i);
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
    if (c === "'") i = skipSingleQuote(cmd, i);
    else if (c === '"') i = skipDoubleQuote(cmd, i);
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
    if (c === "'" || c === '"') {
      const end = c === "'" ? skipSingleQuote(cmd, i) : skipDoubleQuote(cmd, i);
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

function blankUnbalancedHerestringTail(cmd) {
  const out = [];
  let pending = "";
  let inHs = false;
  let hsQuote = "";
  for (const rawLine of cmd.split("\n")) {
    const line = rawLine.endsWith("\r") ? rawLine.slice(0, -1) : rawLine;
    if (inHs) {
      if (line.startsWith(`${hsQuote}@`)) {
        out.push(`${pending}${line.slice(2)}`);
        pending = "";
        inHs = false;
        hsQuote = "";
      }
      continue;
    }
    if (lineConfirmsHerestringOpener(line)) {
      hsQuote = line.slice(-1);
      pending = line.slice(0, -2);
      inHs = true;
      continue;
    }
    out.push(line);
  }
  return inHs ? `${out.join("\n")}${out.length ? "\n" : ""}${pending}` : out.join("\n");
}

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

export function preprocessPowerShellCommand(ctx) {
  let command = ctx.command;
  let attempts = 0;
  let res = classifyPowerShellGitCommand(command, {
    sinkScope: "interrogation-ok",
    rawPayload: ctx.rawPayload,
  });
  while (res.status === "block") {
    if (res.untrusted) {
      const trigger = res.untrustedReason || "herestring-comment-char";
      const ruleId = `powershell-unparsable-${trigger}`;
      return {
        action: "deny",
        hardStop: {
          decision: "deny",
          reason: formatPowerShellUnparsableMessage(trigger, res.herestringQuote),
          ruleId,
          form: ruleId,
        },
      };
    }
    if (attempts > 4) {
      return {
        action: "deny",
        hardStop: {
          decision: "deny",
          reason: PS_SINK_BUDGET_MESSAGE,
          ruleId: "powershell-unparsable-budget-exhausted",
          form: "powershell-unparsable-budget-exhausted",
        },
      };
    }
    const trigger = res.trigger || "unknown";
    if (!ctx.allowSet.has(`ps-unparsable-${trigger}`)) {
      const ruleId = `powershell-unparsable-${trigger}`;
      return {
        action: "deny",
        hardStop: {
          decision: "deny",
          reason: formatPowerShellUnparsableMessage(trigger, res.herestringQuote),
          ruleId,
          form: ruleId,
        },
      };
    }
    command = blankPowerShellSinkOpaqueRegions(command, trigger);
    if (!command.trim()) return { action: "allow", command: "" };
    attempts += 1;
    res = classifyPowerShellGitCommand(command, { sinkScope: "interrogation-ok" });
  }
  if (res.status === "skip") return { action: "allow", command: "" };
  return { action: "parse", command: res.safeCommand };
}
