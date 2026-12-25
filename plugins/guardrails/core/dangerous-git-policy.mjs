#!/usr/bin/env node
import { realpathSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import {
  evaluateCheckout,
  evaluateClean,
  evaluateClone,
  evaluateFetch,
  evaluatePush,
  evaluateReset,
  evaluateRestore,
  evaluateSwitch,
  REMOTE_PROBE_CAP,
  recordFinding,
} from "./dangerous-git-rules.mjs";
import {
  collectGitLocatingOpts,
  defaultListRemotes,
  defaultReadDiscardLoss,
  defaultReadFetchAll,
  defaultReadLocalSourceState,
  defaultReadObjectFormat,
  defaultReadRemoteGroup,
  defaultReadRemoteUrl,
  defaultReadTeamUnpinnedLease,
  extractInheritedLocatingOpts,
} from "./git-probes.mjs";
import { hasDynamicShellExpansion } from "./git-resolve.mjs";
import { preprocessPowerShellCommand } from "./ps-command-classify.mjs";
import {
  composeGitEffectiveDir,
  createShellVarState,
  envSSplit,
  gitAliasReparseCommand,
  parseBashSegments,
  preTaintNonLinearVars,
  resolveGitInvocation,
  resolveLaunched,
  resolveShfmt,
  shellInput,
} from "./shell-parse.mjs";

export {
  abbrevMatch,
  isExcludePathspec,
  isTreeWidePathspec,
  parseTeamYamlDenyOnCrash,
  parseTeamYamlUnpinnedLease,
  TEAM_CONFIG_CANDIDATES,
  TEAM_CONFIG_REL,
} from "./git-probes.mjs";

export const MAX_COMMAND_LEN = 16384;
export const ALIAS_WORK_MAX = 128;

function createEvalContext(input) {
  const env = input.env ?? process.env;
  const platform = input.platform ?? process.platform;
  const allowRaw = Array.isArray(input.allow) ? input.allow.join(",") : String(input.allow ?? "");
  const allowSet = new Set(
    allowRaw
      .split(",")
      .map((t) => t.trim())
      .filter(Boolean),
  );
  let shfmtPath = input.shfmtPath;
  return {
    command: String(input.command ?? ""),
    rawPayload: String(input.rawPayload ?? ""),
    tool: input.tool ?? "Bash",
    cwd: input.cwd || process.cwd(),
    env,
    platform,
    allowSet,
    unpinnedLeaseOption: input.unpinnedLease ?? "allow",
    aliasDepthMax: input.aliasDepthMax ?? 25,
    aliasWorkMax: input.aliasWorkMax ?? ALIAS_WORK_MAX,
    readObjectFormat:
      input.readObjectFormat ?? ((loc) => defaultReadObjectFormat(loc, input.spawnSync)),
    readTeamUnpinnedLease:
      input.readTeamUnpinnedLease ?? ((dir) => defaultReadTeamUnpinnedLease(dir, input.spawnSync)),
    readDiscardLoss:
      input.readDiscardLoss ?? ((request) => defaultReadDiscardLoss(request, env, input.spawnSync)),
    frames: [],
    readLocalSourceState:
      input.readLocalSourceState ??
      ((chdirOpts, p, loc, sub) =>
        defaultReadLocalSourceState(chdirOpts, p, loc, input.spawnSync, sub)),
    readRemoteUrl:
      input.readRemoteUrl ?? ((loc, name) => defaultReadRemoteUrl(loc, name, input.spawnSync)),
    listRemotes: input.listRemotes ?? ((loc) => defaultListRemotes(loc, input.spawnSync)),
    readRemoteGroup:
      input.readRemoteGroup ?? ((loc, name) => defaultReadRemoteGroup(loc, name, input.spawnSync)),
    readFetchAll: input.readFetchAll ?? ((loc) => defaultReadFetchAll(loc, input.spawnSync)),
    remoteProbeCap: input.remoteProbeCap ?? REMOTE_PROBE_CAP,
    parseSegments:
      input.parseSegments ??
      ((cmd) => {
        shfmtPath ??= resolveShfmt(env, platform) ?? undefined;
        return parseBashSegments(cmd, { env, platform, shfmtPath, run: input.spawnSync });
      }),
    oidWidthCache: new Map(),
    unpinnedCache: null,
    aliasMemo: new Set(),
    aliasWork: 0,
    aliasDepth: 0,
    aliasSeen: [],
    shellAliases: new Map(),
    shellAliasSeen: [],
    effectiveBase: input.cwd || process.cwd(),
    inheritedLocatingOpts: [],
    varState: createShellVarState(),
    findings: [],
    warnings: [],
    hardStop: null,
  };
}

function setHardStop(ctx, ruleId, reason, form = ruleId) {
  ctx.hardStop = { decision: "deny", reason, ruleId, form };
}

function denyAliasChain(ctx, ruleId, limit) {
  setHardStop(
    ctx,
    ruleId,
    `BLOCKED: checking this git alias chain needs over ${limit} re-expansions. Run the subcommand directly.`,
  );
}

function admitAliasWork(ctx, kind, payloadWords) {
  const key = JSON.stringify([
    kind,
    ctx.effectiveBase,
    ctx.aliasSeen,
    ctx.shellAliasSeen,
    payloadWords,
  ]);
  if (ctx.aliasMemo.has(key)) return "duplicate";
  ctx.aliasMemo.add(key);
  ctx.aliasWork += 1;
  if (ctx.aliasWork > ctx.aliasWorkMax) {
    denyAliasChain(ctx, "alias-traversal-cap", ctx.aliasWorkMax);
    return "cap";
  }
  return "ok";
}

function expandAliases(ctx, inv, locatingOpts) {
  if (inv.aliasTerm === "config-env") {
    setHardStop(
      ctx,
      "config-env-alias",
      `BLOCKED: git alias '${inv.sub}' is defined via --config-env, so its expansion cannot be checked. Define it in git config or run the subcommand directly.`,
    );
    return;
  }
  if (inv.aliasTerm !== "inline" || ctx.aliasSeen.includes(inv.sub)) return;
  if (ctx.aliasDepth >= ctx.aliasDepthMax) {
    denyAliasChain(ctx, "alias-depth-cap", ctx.aliasDepthMax);
    return;
  }
  const savedSeen = [...ctx.aliasSeen];
  const savedBase = ctx.effectiveBase;
  ctx.aliasDepth += 1;
  ctx.aliasSeen = [...savedSeen, inv.sub];

  for (const exp of inv.aliasExpansions) {
    if (!exp || ctx.hardStop) continue;
    if (exp.startsWith("!")) {
      const reparse = gitAliasReparseCommand(exp, inv.words.slice(inv.subIdx + 1));
      const savedInherited = [...ctx.inheritedLocatingOpts];
      ctx.aliasSeen = [];
      ctx.inheritedLocatingOpts = extractInheritedLocatingOpts(inv.gi, inv.subIdx, inv.words);
      ctx.effectiveBase = composeGitEffectiveDir(savedBase, locatingOpts.slice(2));
      if (admitAliasWork(ctx, "shell", [reparse]) === "ok") {
        const savedVars = ctx.varState;
        ctx.varState = createShellVarState();
        evaluateCommandText(ctx, reparse);
        ctx.varState = savedVars;
      }
      ctx.effectiveBase = savedBase;
      ctx.inheritedLocatingOpts = savedInherited;
      ctx.aliasSeen = [...savedSeen, inv.sub];
    } else {
      const expWords = envSSplit(exp);
      const nextWords = [
        ...inv.words.slice(0, inv.subIdx),
        ...expWords,
        ...inv.words.slice(inv.subIdx + 1),
      ];
      if (admitAliasWork(ctx, "git", nextWords) === "ok") {
        evaluateSegment(ctx, nextWords, { provenAssign: false });
      }
    }
  }
  ctx.aliasDepth -= 1;
  ctx.aliasSeen = savedSeen;
  ctx.effectiveBase = savedBase;
}

const GUARDED_GIT_SUBCOMMANDS = new Set([
  "push",
  "reset",
  "clean",
  "checkout",
  "switch",
  "restore",
]);

function checkDynamicGitArgs(ctx, inv) {
  const tokens = GUARDED_GIT_SUBCOMMANDS.has(inv.sub)
    ? inv.words.slice(inv.gi + 1)
    : [inv.words[inv.subIdx], ...inv.configEntries.map((entry) => entry.value)];
  for (const tok of tokens) {
    if (hasDynamicShellExpansion(tok)) {
      recordFinding(
        ctx,
        "dynamic-git-arg",
        `BLOCKED: git argument '${tok}' contains an unresolved shell expansion that cannot be verified statically.`,
        "Pass literal git subcommands and arguments instead",
      );
    }
  }
}

function aliasMayRunGit(aliases, text, seen = new Set()) {
  for (const [name, value] of aliases) {
    if (seen.has(name) || !text.includes(name)) continue;
    if (/git/i.test(value)) return true;
    seen.add(name);
    if (aliasMayRunGit(aliases, value, seen)) return true;
  }
  return false;
}

function mayRunGit(ctx, text) {
  const joined = text.replaceAll("\\\n", "");
  if (joined.includes("$'")) return true;
  const bare = joined.replace(/[\\'"]/g, "");
  const namesGit = (value) => /git/i.test(value);
  return (
    namesGit(bare) ||
    (bare.includes("$") && [...ctx.varState.vars.values()].some(namesGit)) ||
    aliasMayRunGit(ctx.shellAliases, bare)
  );
}

function evaluateLiftedText(
  ctx,
  text,
  base,
  { childShell = false, isolateAliases = false, frameWords = null } = {},
) {
  const savedBase = ctx.effectiveBase;
  const savedVars = ctx.varState;
  const savedAliases = ctx.shellAliases;
  ctx.effectiveBase = base;
  if (childShell) {
    ctx.varState = createShellVarState();
    ctx.shellAliases = new Map();
  } else if (isolateAliases) {
    ctx.shellAliases = new Map(ctx.shellAliases);
  }
  ctx.frames.push(frameWords ? [text, ...frameWords] : [text]);
  evaluateCommandText(ctx, text);
  ctx.frames.pop();
  ctx.shellAliases = savedAliases;
  ctx.varState = savedVars;
  ctx.effectiveBase = savedBase;
}

function trapAction(words) {
  const k = words[1] === "--" ? 2 : 1;
  return k + 1 < words.length && !words[k].startsWith("-") ? words[k] : null;
}

function applyShellAliasDef(ctx, words) {
  for (const word of words.slice(1)) {
    const m = /^([^!=-][^=]*)=(.*)$/s.exec(word);
    if (m) ctx.shellAliases.set(m[1], m[2]);
  }
}

function applyShellUnalias(ctx, words) {
  let opts = true;
  for (const word of words.slice(1)) {
    if (opts && word === "--") {
      opts = false;
    } else if (opts && word === "-a") {
      ctx.shellAliases.clear();
    } else if (!opts || !word.startsWith("-")) {
      ctx.shellAliases.delete(word);
    }
  }
}

function evaluateLaunchedCommand(ctx, launchedWords, base, words, segMeta) {
  const { operand, readsStdin } = shellInput(launchedWords, ctx.platform);
  if (operand !== null) {
    evaluateLiftedText(ctx, operand, base, { childShell: true, frameWords: words });
    return true;
  }
  if (readsStdin) {
    const text = segMeta?.stdin ?? null;
    if (text !== null && mayRunGit(ctx, text)) {
      evaluateLiftedText(ctx, text, base, { childShell: true, frameWords: words });
    }
    return true;
  }
  const head = launchedWords[0];
  if (head === "alias") {
    applyShellAliasDef(ctx, launchedWords);
    return true;
  }
  if (head === "unalias") {
    applyShellUnalias(ctx, launchedWords);
    return true;
  }
  if (head === "trap") {
    const action = trapAction(launchedWords);
    if (action !== null && mayRunGit(ctx, action)) {
      evaluateLiftedText(ctx, action, base, { isolateAliases: true, frameWords: words });
    }
    ctx.varState.stale = true;
    return true;
  }
  return false;
}

function evaluateLaunchedText(ctx, words, segMeta) {
  const launched = resolveLaunched(words, ctx.platform);
  if (!launched) return false;
  const base = composeGitEffectiveDir(
    ctx.effectiveBase,
    launched.wrapperDirs.flatMap((dir) => ["-C", dir]),
  );
  if (launched.kind === "shell") {
    if (mayRunGit(ctx, launched.text)) {
      evaluateLiftedText(ctx, launched.text, base, { childShell: true, frameWords: words });
    }
    return true;
  }
  if (launched.kind === "eval") {
    if (!mayRunGit(ctx, launched.text)) return false;
    evaluateLiftedText(ctx, launched.text, base, { frameWords: words });
    ctx.varState.stale = true;
    return true;
  }
  return evaluateLaunchedCommand(ctx, launched.words, base, words, segMeta);
}

function evaluateShellAlias(ctx, words, canExpand) {
  const at = words.findIndex((w) => !w.includes("="));
  const name = words[at];
  if (at < 0 || !ctx.shellAliases.has(name) || ctx.shellAliasSeen.includes(name)) return false;
  if (!canExpand(name)) return false;
  const text = gitAliasReparseCommand(`!${ctx.shellAliases.get(name)}`, words.slice(at + 1));
  if (!mayRunGit(ctx, text)) return false;
  const savedSeen = ctx.shellAliasSeen;
  ctx.shellAliasSeen = [...savedSeen, name];
  if (admitAliasWork(ctx, "shell", [text]) === "ok") {
    evaluateLiftedText(ctx, text, ctx.effectiveBase, { frameWords: words });
  }
  ctx.shellAliasSeen = savedSeen;
  return true;
}

function evaluateSegment(ctx, words, segMeta = null) {
  if (ctx.hardStop || words.length === 0) return;
  if (evaluateLaunchedText(ctx, words, segMeta)) return;
  const inv = resolveGitInvocation(words, ctx.varState, ctx.platform, segMeta);
  if (!inv) return;
  inv.segmentWords = words;
  checkDynamicGitArgs(ctx, inv);
  const locatingOpts = collectGitLocatingOpts({
    gi: inv.gi,
    subIdx: inv.subIdx,
    words: inv.words,
    base: ctx.effectiveBase,
    wrapperDirs: inv.wrapperDirs,
    inheritedOpts: ctx.inheritedLocatingOpts,
  });
  expandAliases(ctx, inv, locatingOpts);
  if (ctx.hardStop) return;

  switch (inv.sub) {
    case "push":
      evaluatePush(ctx, inv.words, inv.subIdx, locatingOpts);
      break;
    case "reset":
      evaluateReset(ctx, inv.words, inv.subIdx, inv);
      break;
    case "clean":
      evaluateClean(ctx, inv.words, inv.subIdx, inv);
      break;
    case "checkout":
      evaluateCheckout(ctx, inv.words, inv.subIdx, inv);
      break;
    case "switch":
      evaluateSwitch(ctx, inv.words, inv.subIdx, inv);
      break;
    case "restore":
      evaluateRestore(ctx, inv.words, inv.subIdx, inv);
      break;
    case "clone":
      evaluateClone(ctx, inv.words, inv.subIdx, locatingOpts);
      break;
    case "fetch":
    case "pull":
      evaluateFetch(ctx, inv.sub, inv.words, inv.subIdx, locatingOpts);
      break;
    default:
      break;
  }
}

function evaluateCommandText(ctx, commandText) {
  if (ctx.hardStop) return;
  const parsed = ctx.parseSegments(commandText);
  if (!parsed.ok) {
    setHardStop(ctx, "shfmt-unparsable", parsed.reason, "");
    return;
  }
  const meta = parsed.segmentMeta ?? [];
  preTaintNonLinearVars(ctx.varState, parsed.segments, meta);
  const aliasesFromBefore = new Set(ctx.shellAliases.keys());
  const canExpandAlias = (name) => commandText.includes("\n") || aliasesFromBefore.has(name);
  for (let i = 0; i < parsed.segments.length; i += 1) {
    evaluateShellAlias(ctx, parsed.segments[i], canExpandAlias);
    if (ctx.hardStop) return;
    evaluateSegment(ctx, parsed.segments[i], meta[i] ?? null);
    if (ctx.hardStop) return;
  }
}

function structuralDeny(form, reason) {
  return {
    decision: "deny",
    reason,
    ruleId: form,
    form,
    findings: [{ form, ruleId: form, reason }],
    warnings: [],
    structural: true,
  };
}

/**
 * Evaluate a shell command for irreversible git operations.
 * Pure, harness-agnostic entry point usable from any editor, agent harness, or CI script.
 */
export function evaluateDangerousGitCommand(input) {
  const command = String(input?.command ?? "");
  if (!command) {
    return { decision: "allow", reason: "", ruleId: "", form: "", findings: [], warnings: [] };
  }
  if (command.includes("\0")) {
    return structuralDeny(
      "nul-byte",
      "BLOCKED: the payload carries a NUL byte. Reissue the call without it.",
    );
  }
  if (command.length > MAX_COMMAND_LEN) {
    return structuralDeny(
      "too-long",
      `BLOCKED: command over ${MAX_COMMAND_LEN} chars is too long to check. Write file content with the Write tool, or split the command into shorter ones.`,
    );
  }
  const ctx = createEvalContext(input);
  let textToParse = command;
  if (ctx.tool === "PowerShell") {
    const ps = preprocessPowerShellCommand(ctx);
    if (ps.action === "deny") {
      ctx.hardStop = ps.hardStop;
    } else if (ps.action === "allow") {
      textToParse = "";
    } else {
      textToParse = ps.command;
    }
  }
  if (!ctx.hardStop && textToParse) {
    ctx.frames.push([textToParse]);
    evaluateCommandText(ctx, textToParse);
  }

  if (ctx.hardStop) {
    return {
      decision: ctx.hardStop.decision,
      reason: ctx.hardStop.reason,
      ruleId: ctx.hardStop.ruleId,
      form: ctx.hardStop.form,
      findings: ctx.findings.length > 0 ? ctx.findings : [ctx.hardStop],
      warnings: ctx.warnings,
      structural: true,
    };
  }
  if (ctx.findings.length > 0) {
    return {
      decision: "deny",
      reason: ctx.findings.map((f) => f.reason).join("\n\n"),
      ruleId: ctx.findings[0].ruleId,
      form: ctx.findings[0].form,
      findings: ctx.findings,
      warnings: ctx.warnings,
    };
  }
  return {
    decision: "allow",
    reason: "",
    ruleId: "",
    form: "",
    findings: [],
    warnings: ctx.warnings,
  };
}

export function parseCliArgs(argv) {
  const opts = {
    command: null,
    stdin: false,
    cwd: process.cwd(),
    tool: "Bash",
    allow: "",
    unpinnedLease: "allow",
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--command") opts.command = argv[++i] ?? "";
    else if (arg === "--stdin") opts.stdin = true;
    else if (arg === "--cwd") opts.cwd = argv[++i] ?? process.cwd();
    else if (arg === "--tool") opts.tool = argv[++i] ?? "Bash";
    else if (arg === "--allow") opts.allow = argv[++i] ?? "";
    else if (arg === "--unpinned-lease") opts.unpinnedLease = argv[++i] ?? "allow";
    else if (arg === "-h" || arg === "--help") return { help: true };
    else return { error: `unknown option: ${arg}` };
  }
  if (!opts.stdin && opts.command === null) {
    return { error: "missing required --command <cmd> or --stdin" };
  }
  return opts;
}

async function readAllStdin() {
  const chunks = [];
  for await (const chunk of process.stdin) chunks.push(chunk);
  return Buffer.concat(chunks).toString("utf8");
}

async function main() {
  const parsed = parseCliArgs(process.argv.slice(2));
  if (parsed.help) {
    process.stdout.write(
      "usage: node dangerous-git-policy.mjs --command <cmd> [--cwd <dir>] [--tool Bash|PowerShell] [--allow <csv>] [--unpinned-lease allow|block]\n",
    );
    process.exit(0);
  }
  if (parsed.error) {
    process.stderr.write(`dangerous-git-policy: ${parsed.error}\n`);
    process.exit(1);
  }
  let input = parsed;
  if (parsed.stdin) {
    try {
      const body = JSON.parse(await readAllStdin());
      input = { ...parsed, ...body };
    } catch (err) {
      process.stderr.write(`dangerous-git-policy: invalid JSON on stdin: ${err.message}\n`);
      process.exit(1);
    }
  }
  const result = evaluateDangerousGitCommand(input);
  process.stdout.write(
    `${JSON.stringify({
      decision: result.decision,
      reason: result.reason,
      ruleId: result.ruleId,
      form: result.form,
      findings: result.findings,
    })}\n`,
  );
  process.exit(result.decision === "deny" ? 2 : 0);
}

function invokedDirectly() {
  const arg = process.argv[1];
  if (!arg) return false;
  try {
    return realpathSync(arg) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return path.resolve(arg) === fileURLToPath(import.meta.url);
  }
}

if (invokedDirectly()) {
  await main();
}
