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
import { hasDynamicShellExpansion } from "./git-resolve.mjs";
import {
  collectGitLocatingOpts,
  defaultListRemotes,
  defaultReadFetchAll,
  defaultReadLocalSourceState,
  defaultReadObjectFormat,
  defaultReadRemoteGroup,
  defaultReadRemoteUrl,
  defaultReadTeamUnpinnedLease,
  defaultReadTempScratch,
  extractInheritedLocatingOpts,
} from "./git-probes.mjs";
import { preprocessPowerShellCommand } from "./ps-command-classify.mjs";
import {
  composeGitEffectiveDir,
  createShellVarState,
  envSSplit,
  gitAliasReparseCommand,
  parseBashSegments,
  preTaintNonLinearVars,
  resolveGitInvocation,
  shellCOperand,
} from "./shell-parse.mjs";

export {
  abbrevMatch,
  isExcludePathspec,
  isTreeWidePathspec,
  parseTeamYamlDenyOnCrash,
  parseTeamYamlUnpinnedLease,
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
    readTempScratch:
      input.readTempScratch ??
      ((loc) => defaultReadTempScratch(loc, env, platform, input.spawnSync)),
    readLocalSourceState:
      input.readLocalSourceState ??
      ((chdirOpts, p, loc, sub) => defaultReadLocalSourceState(chdirOpts, p, loc, input.spawnSync, sub)),
    readRemoteUrl:
      input.readRemoteUrl ?? ((loc, name) => defaultReadRemoteUrl(loc, name, input.spawnSync)),
    listRemotes: input.listRemotes ?? ((loc) => defaultListRemotes(loc, input.spawnSync)),
    readRemoteGroup:
      input.readRemoteGroup ??
      ((loc, name) => defaultReadRemoteGroup(loc, name, input.spawnSync)),
    readFetchAll: input.readFetchAll ?? ((loc) => defaultReadFetchAll(loc, input.spawnSync)),
    remoteProbeCap: input.remoteProbeCap ?? REMOTE_PROBE_CAP,
    parseSegments:
      input.parseSegments ??
      ((cmd) =>
        parseBashSegments(cmd, {
          env,
          platform,
          shfmtPath: input.shfmtPath,
          run: input.spawnSync,
        })),
    oidWidthCache: new Map(),
    tempScratchCache: new Map(),
    unpinnedCache: null,
    aliasMemo: new Set(),
    aliasWork: 0,
    aliasDepth: 0,
    aliasSeen: [],
    effectiveBase: input.cwd || process.cwd(),
    inheritedLocatingOpts: [],
    varState: createShellVarState(),
    findings: [],
    warnings: [],
    hardStop: null,
  };
}

function admitAliasWork(ctx, kind, payloadWords) {
  const key = JSON.stringify([kind, ctx.effectiveBase, ctx.aliasSeen, payloadWords]);
  if (ctx.aliasMemo.has(key)) return "duplicate";
  ctx.aliasMemo.add(key);
  ctx.aliasWork += 1;
  if (ctx.aliasWork > ctx.aliasWorkMax) {
    ctx.hardStop = {
      decision: "deny",
      reason: `BLOCKED: checking this git alias chain needs over ${ctx.aliasWorkMax} re-expansions. Run the subcommand directly.`,
      ruleId: "alias-traversal-cap",
      form: "alias-traversal-cap",
    };
    return "cap";
  }
  return "ok";
}

function expandAliases(ctx, inv, locatingOpts) {
  if (inv.aliasTerm === "config-env") {
    ctx.hardStop = {
      decision: "deny",
      reason: `BLOCKED: git alias '${inv.sub}' is defined via --config-env, so its expansion cannot be checked. Define it in git config or run the subcommand directly.`,
      ruleId: "config-env-alias",
      form: "config-env-alias",
    };
    return;
  }
  if (inv.aliasTerm !== "inline" || ctx.aliasSeen.includes(inv.sub)) return;
  if (ctx.aliasDepth >= ctx.aliasDepthMax) {
    ctx.hardStop = {
      decision: "deny",
      reason: `BLOCKED: checking this git alias chain needs over ${ctx.aliasWorkMax} re-expansions. Run the subcommand directly.`,
      ruleId: "alias-depth-cap",
      form: "alias-depth-cap",
    };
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
      if (ctx.hardStop) return;
    }
  }
}

function evaluateSegment(ctx, words, segMeta = null) {
  if (ctx.hardStop || words.length === 0) return;
  const subCmd = shellCOperand(words, ctx.platform);
  if (subCmd !== null) {
    const savedVars = ctx.varState;
    ctx.varState = createShellVarState();
    evaluateCommandText(ctx, subCmd);
    ctx.varState = savedVars;
    return;
  }
  const inv = resolveGitInvocation(words, ctx.varState, ctx.platform, segMeta);
  if (!inv) return;
  checkDynamicGitArgs(ctx, inv);
  if (ctx.hardStop) return;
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
      evaluateReset(ctx, inv.words, inv.subIdx, locatingOpts, inv);
      break;
    case "clean":
      evaluateClean(ctx, inv.words, inv.subIdx, locatingOpts, inv);
      break;
    case "checkout":
      evaluateCheckout(ctx, inv.words, inv.subIdx);
      break;
    case "switch":
      evaluateSwitch(ctx, inv.words, inv.subIdx);
      break;
    case "restore":
      evaluateRestore(ctx, inv.words, inv.subIdx);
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
    ctx.hardStop = {
      decision: "deny",
      reason: parsed.reason,
      ruleId: "shfmt-unparsable",
      form: "",
    };
    return;
  }
  const meta = parsed.segmentMeta ?? [];
  preTaintNonLinearVars(ctx.varState, parsed.segments, meta);
  for (let i = 0; i < parsed.segments.length; i += 1) {
    evaluateSegment(ctx, parsed.segments[i], meta[i] ?? null);
    if (ctx.hardStop) return;
  }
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
    const reason = "BLOCKED: the payload carries a NUL byte. Reissue the call without it.";
    return {
      decision: "deny",
      reason,
      ruleId: "nul-byte",
      form: "nul-byte",
      findings: [{ form: "nul-byte", ruleId: "nul-byte", reason }],
      warnings: [],
    };
  }
  if (command.length > MAX_COMMAND_LEN) {
    const reason = `BLOCKED: command over ${MAX_COMMAND_LEN} chars is too long to check. Split it into shorter commands.`;
    return {
      decision: "deny",
      reason,
      ruleId: "too-long",
      form: "too-long",
      findings: [{ form: "too-long", ruleId: "too-long", reason }],
      warnings: [],
    };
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
  main();
}
