#!/usr/bin/env node
import { spawn, spawnSync } from "node:child_process";
import path from "node:path";
import process from "node:process";

import {
  evaluateDangerousGitCommand,
  parseTeamYamlDenyOnCrash,
  TEAM_CONFIG_REL,
} from "../core/dangerous-git-policy.mjs";
import { extractBashSubject } from "../core/shell-parse.mjs";

const GUARD_NAME = "block-dangerous-git";
const HARD_STRUCTURAL_RULES = new Set([
  "nul-byte",
  "too-long",
  "shfmt-unparsable",
  "config-env-alias",
  "alias-depth-cap",
  "alias-traversal-cap",
]);
const isHardStructuralRule = (ruleId) =>
  HARD_STRUCTURAL_RULES.has(ruleId) || String(ruleId ?? "").startsWith("powershell-unparsable-");
const CORRELATION_KEYS = ["session_id", "prompt_id", "tool_use_id", "agent_id"];
const CORR_VAL_RE = /^[A-Za-z0-9._-]+$/;

function stdinIdleMs(env) {
  const raw = env.CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT;
  const secs = raw && /^[0-9]+$/.test(raw) ? Number(raw) : 2;
  return Math.max(1, secs) * 1000;
}

function readStdinBounded(idleMs) {
  return new Promise((resolve) => {
    const chunks = [];
    let settled = false;
    const finish = (res) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      process.stdin.removeAllListeners();
      process.stdin.pause();
      resolve(res);
    };
    let timer = setTimeout(() => finish({ stalled: true, raw: "" }), idleMs);
    process.stdin.on("data", (chunk) => {
      clearTimeout(timer);
      timer = setTimeout(() => finish({ stalled: true, raw: "" }), idleMs);
      chunks.push(chunk);
    });
    process.stdin.on("end", () => {
      finish({ stalled: false, raw: Buffer.concat(chunks).toString("utf8") });
    });
    process.stdin.on("error", () => finish({ stalled: false, raw: "" }));
  });
}

async function isSessionAttended(env) {
  try {
    const mod = await import("./session-attended.mjs");
    return typeof mod.sessionAttended === "function" && mod.sessionAttended(env) === true;
  } catch {
    return false;
  }
}

function emitTelemetry(status, form, toolName, command, payload, startMs, env) {
  const sinkRaw = env.HOOK_TELEMETRY_SINK;
  if (!sinkRaw || sinkRaw.startsWith("@")) return;
  const isAbs = sinkRaw.startsWith("/") || /^[A-Za-z]:[/\\]/.test(sinkRaw);
  const projectDir = env.CLAUDE_PROJECT_DIR || "";
  if (!isAbs && !projectDir) return;
  const sinkPath = isAbs ? sinkRaw : path.join(projectDir, sinkRaw);

  const envelope = {
    schema_version: "1.1",
    timestamp: new Date().toISOString().replace(/\.\d{3}Z$/, "Z"),
    hook: GUARD_NAME,
    hook_event: "PreToolUse",
    status,
    duration_ms: Math.max(0, Math.round(performance.now() - startMs)),
  };
  for (const key of CORRELATION_KEYS) {
    const val = payload?.[key];
    if (typeof val === "string" && CORR_VAL_RE.test(val)) envelope[key] = val;
  }
  envelope.data = {
    tool: toolName,
    subject: extractBashSubject(toolName, command),
    form,
  };

  try {
    const child = spawn(sinkPath, [], {
      stdio: ["pipe", "ignore", "ignore"],
      detached: true,
      windowsHide: true,
    });
    child.on("error", () => {});
    child.stdin.on("error", () => {});
    child.stdin.end(`${JSON.stringify(envelope)}\n`);
    child.unref();
  } catch {}
}

function shouldDenyOnCrash(env) {
  const optList = String(env.CLAUDE_PLUGIN_OPTION_DENY_ON_CRASH ?? "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  const optHits = optList.includes(GUARD_NAME);
  let teamHits = false;
  try {
    const cwd = env.CLAUDE_PROJECT_DIR || process.cwd();
    const res = spawnSync(
      "git",
      [
        "--no-pager",
        "-c",
        "core.fsmonitor=false",
        "-c",
        "core.hooksPath=/dev/null",
        "-C",
        cwd,
        "show",
        `refs/remotes/origin/HEAD:${TEAM_CONFIG_REL}`,
      ],
      { encoding: "utf8", timeout: 2000, windowsHide: true },
    );
    if (res.status === 0) {
      const parsed = parseTeamYamlDenyOnCrash(res.stdout);
      if (parsed.ok && parsed.entries.includes(GUARD_NAME)) teamHits = true;
    }
  } catch {}
  return { optHits, teamHits };
}

function handleInternalError(err, env) {
  const detail = err instanceof Error ? err.message : String(err);
  process.stderr.write(`${detail}\n`);
  const { optHits, teamHits } = shouldDenyOnCrash(env);
  if (optHits || teamHits) {
    const why =
      optHits && teamHits
        ? `the deny_on_crash option and deny_on_crash in ${TEAM_CONFIG_REL} both name this guard`
        : optHits
          ? "the deny_on_crash option names this guard"
          : `deny_on_crash in ${TEAM_CONFIG_REL} names this guard`;
    process.stderr.write(
      `guardrails ${GUARD_NAME}: guard did not run (internal error, rc=1); deny-on-crash: this tool call is denied because ${why}.\n`,
    );
    process.exit(2);
  }
  const msg = `guardrails ${GUARD_NAME}: guard did not run (internal error, rc=1); this call was not checked. Details: claude --debug.`;
  process.stderr.write(`${msg}\n`);
  process.stdout.write(`${JSON.stringify({ systemMessage: msg })}\n`);
  process.exit(0);
}

function parsePayload(raw) {
  if (!raw.trim()) return { empty: true };
  if (raw.includes("\0")) return { nul: true };
  try {
    const payload = JSON.parse(raw);
    return { payload };
  } catch {
    return { unparsable: true };
  }
}

async function readHookPayload(env) {
  const stdinResult = await readStdinBounded(stdinIdleMs(env));
  if (stdinResult.stalled) {
    process.stderr.write("BLOCKED: hook stdin stalled before closing.\n");
    process.exit(2);
  }
  const parsed = parsePayload(stdinResult.raw);
  if (parsed.empty) process.exit(0);
  if (parsed.nul) {
    process.stderr.write("BLOCKED: the payload carries a NUL byte. Reissue the call without it.\n");
    process.exit(2);
  }
  if (parsed.unparsable) {
    process.stderr.write("BLOCKED: the hook payload could not be parsed.\n");
    process.exit(2);
  }
  return { payload: parsed.payload, raw: stdinResult.raw };
}

function respondWithVerdict(verdict, ctx) {
  for (const w of verdict.warnings) process.stderr.write(`${w}\n`);
  if (verdict.decision === "allow") {
    emitTelemetry("ok", "", ctx.toolName, ctx.command, ctx.payload, ctx.startMs, ctx.env);
    process.exit(0);
  }
  if (verdict.decision === "ask") {
    for (const f of verdict.findings) {
      emitTelemetry(
        "blocked",
        f.form,
        ctx.toolName,
        ctx.command,
        ctx.payload,
        ctx.startMs,
        ctx.env,
      );
    }
    process.stdout.write(
      `${JSON.stringify({
        hookSpecificOutput: {
          hookEventName: "PreToolUse",
          permissionDecision: "ask",
          permissionDecisionReason: verdict.reason,
        },
      })}\n`,
    );
    process.exit(0);
  }
  if (verdict.form) {
    emitTelemetry(
      "blocked",
      verdict.form,
      ctx.toolName,
      ctx.command,
      ctx.payload,
      ctx.startMs,
      ctx.env,
    );
  }
  process.stderr.write(`${verdict.reason}\n`);
  if (ctx.attended && ctx.unwatched && !isHardStructuralRule(verdict.ruleId)) {
    process.stderr.write(
      `Nobody is watching this session (GUARDRAILS_SESSION_UNWATCHED=1), so this was refused instead of asked.\nDo not retry it another way. Leave it for a person to run later, and report this command:\n${ctx.command}\n`,
    );
  }
  process.exit(2);
}

async function run() {
  const env = process.env;
  if ((env.CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ENABLED ?? "true") !== "true") {
    process.exit(0);
  }
  const startMs = performance.now();
  const { payload, raw } = await readHookPayload(env);
  const command = payload?.tool_input?.command;
  if (typeof command !== "string" || !command) process.exit(0);

  const toolName =
    typeof payload?.tool_name === "string" && payload.tool_name ? payload.tool_name : "Bash";
  const cwd =
    (typeof payload?.cwd === "string" && payload.cwd) || env.CLAUDE_PROJECT_DIR || process.cwd();
  const attended = await isSessionAttended(env);
  const unwatched = env.GUARDRAILS_SESSION_UNWATCHED === "1";
  const depthRaw = env.GUARDRAILS_ALIAS_DEPTH_MAX;
  const aliasDepthMax = depthRaw && /^[0-9]+$/.test(depthRaw) ? Number(depthRaw) : undefined;

  const verdict = evaluateDangerousGitCommand({
    command,
    rawPayload: raw,
    tool: toolName,
    cwd,
    env,
    allow: env.CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW ?? "",
    unpinnedLease: env.CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE ?? "allow",
    attended,
    unwatched,
    aliasDepthMax,
  });
  respondWithVerdict(verdict, { toolName, command, payload, startMs, env, attended, unwatched });
}

run().catch((err) => handleInternalError(err, process.env));
