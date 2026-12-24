#!/usr/bin/env node

import { spawn } from "node:child_process";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

import { isHookEnabled } from "../lib/hook-enabled.mjs";

export const HOOK = "agent-brief-check";
export const MAX_STDIN_BYTES = 2 * 1024 * 1024;
const IDLE_MS = 2000;
const CORRELATION_KEYS = ["session_id", "prompt_id", "tool_use_id", "agent_id"];
const PLAIN_ID = /^[A-Za-z0-9._-]+$/;
const AGENT_TYPE = /^[A-Za-z0-9._:-]{1,128}$/;
const PLUGIN_AGENT = /^[A-Za-z0-9._-]+:[A-Za-z0-9._-]+$/;
const LABELED_LINE = /^[A-Z][A-Za-z0-9-]*(?: [A-Za-z0-9-]+){0,2}:\s+\S/;
const MIN_LABELED_LINES = 3;

export const PARTS = [
  {
    id: "why",
    label: "the goal and why it is wanted",
    cues: [
      /\bwhy\b/,
      /\bbecause\b/,
      /\bso that\b/,
      /\bin order to\b/,
      /\bgoals?\b/,
      /\bpurpose\b/,
      /\breason\b/,
      /\bmotivat/,
      /\bobjective\b/,
    ],
  },
  {
    id: "done",
    label: "a done-when check",
    cues: [
      /\bdone\b/,
      /\bacceptance\b/,
      /\bsuccess (criteri|means|looks)/,
      /\b(complete|finished) when\b/,
      /\bcriteri(a|on)\b/,
      /\bmust pass\b/,
      /\bverif(y|ied|ication)\b/,
      /\bpass\/fail\b/,
    ],
  },
  {
    id: "stop",
    label: "when to stop and ask",
    cues: [
      /\bstop\b/,
      /\bescalat/,
      /\bask (me|first|before|the user|the parent|back)\b/,
      /\b(unsure|uncertain|ambiguous|blocked|stuck|in doubt)\b/,
      /\b(do not|don't|never) (guess|assume|improvise)\b/,
      /\bcheck (back )?with\b/,
    ],
  },
  {
    id: "context",
    label: "the context it cannot find by reading the repo",
    cues: [
      /\bcontext\b/,
      /\bbackground(:| on\b| info)/,
      /\balready (tried|ruled out|checked|know|decided|confirmed|found|fixed)\b/,
      /\bruled out\b/,
      /\bdecided\b/,
      /\bdecisions?\b/,
      /\bwe (found|know|learned|tried|saw)\b/,
      /\bpreviously\b/,
      /\bconstraints?\b/,
      /\b(you|it) (can't|cannot|do not|don't|won't) (see|know|find|have)\b/,
      /\b(did not|didn't) inherit\b/,
      /\bnote that\b/,
    ],
  },
  {
    id: "return",
    label: "the shape of its return",
    cues: [
      /\breturn\b/,
      /\breport\b/,
      /\brespond\b/,
      /\breply\b/,
      /\boutput\b/,
      /\bformat\b/,
      /\bdeliverables?\b/,
      /\bsummar(y|ise|ize)\b/,
      /\b(under|at most|no more than|within) \d+ (words|lines|bullets|items|characters)\b/,
      /\bjson\b/,
      /\bbullets?\b/,
    ],
  },
];

export function missingParts(prompt) {
  const text = String(prompt ?? "").toLowerCase();
  return PARTS.filter((part) => !part.cues.some((cue) => cue.test(text))).map((part) => part.id);
}

export function contextFor(missing) {
  if (missing.length === 0) return null;
  const labels = PARTS.filter((part) => missing.includes(part.id)).map((part) => part.label);
  return (
    `session-flow brief check (advisory; the spawn went ahead): this Agent prompt is missing ${labels.join("; ")}. ` +
    "A subagent sees none of this conversation, so its brief has to carry these. " +
    "/session-flow:orchestrate imperative 2, SPEC EVERY SPAWN, says what each part asks for. " +
    "If the result shows the gap, add the missing parts to the next message to this worker or to the next brief."
  );
}

export function isLabeledEnvelope(subagentType, prompt) {
  if (typeof subagentType !== "string" || !PLUGIN_AGENT.test(subagentType)) return false;
  const lines = String(prompt ?? "")
    .split(/\r\n?|\n/)
    .map((line) => line.trim())
    .filter(Boolean);
  return lines.length >= MIN_LABELED_LINES && lines.every((line) => LABELED_LINE.test(line));
}

export function decide(payload) {
  if (payload?.tool_name !== "Agent" || payload.tool_input?.subagent_type === "fork") return null;
  const prompt = typeof payload.tool_input?.prompt === "string" ? payload.tool_input.prompt : "";
  const missing = missingParts(prompt);
  if (missing.length > 0 && isLabeledEnvelope(payload.tool_input?.subagent_type, prompt)) {
    return { missing, context: null, skipped: "labeled-envelope" };
  }
  return { missing, context: contextFor(missing) };
}

export function envelope(payload, verdict, durationMs) {
  const env = {
    schema_version: "1.1",
    timestamp: new Date().toISOString().replace(/\.\d{3}Z$/, "Z"),
    hook: HOOK,
    hook_event: "PreToolUse",
    status: "ok",
    duration_ms: Math.max(0, Math.round(durationMs)),
  };
  for (const key of CORRELATION_KEYS) {
    const val = payload?.[key];
    if (typeof val === "string" && PLAIN_ID.test(val)) env[key] = val;
  }
  const prompt = payload?.tool_input?.prompt;
  const agentType = payload?.tool_input?.subagent_type;
  env.data = {
    verdict: verdict.missing.length === 0 ? "complete" : "incomplete",
    missing: verdict.missing,
    prompt_chars: typeof prompt === "string" ? prompt.length : 0,
  };
  if (typeof agentType === "string" && AGENT_TYPE.test(agentType))
    env.data.subagent_type = agentType;
  if (verdict.skipped) env.data.skipped = verdict.skipped;
  return env;
}

function emitTelemetry(record, procEnv) {
  const sink = procEnv.HOOK_TELEMETRY_SINK;
  if (!sink || sink.startsWith("@")) return;
  const isAbs = sink.startsWith("/") || /^[A-Za-z]:[/\\]/.test(sink);
  const projectDir = procEnv.CLAUDE_PROJECT_DIR || "";
  if (!isAbs && !projectDir) return;
  try {
    const child = spawn(isAbs ? sink : join(projectDir, sink), [], {
      stdio: ["pipe", "ignore", "ignore"],
      detached: true,
      windowsHide: true,
    });
    child.on("error", () => {});
    child.stdin.on("error", () => {});
    child.stdin.end(`${JSON.stringify(record)}\n`);
    child.unref();
  } catch {}
}

function readStdin(done) {
  const chunks = [];
  let size = 0;
  let finished = false;
  const finish = (text) => {
    if (finished) return;
    finished = true;
    clearTimeout(timer);
    process.stdin.destroy();
    done(text);
  };
  const timer = setTimeout(() => finish(null), IDLE_MS);
  process.stdin.on("data", (chunk) => {
    size += chunk.length;
    if (size > MAX_STDIN_BYTES) return finish(null);
    chunks.push(chunk);
    timer.refresh();
  });
  process.stdin.on("end", () => finish(Buffer.concat(chunks).toString("utf8")));
  process.stdin.on("error", () => finish(null));
}

function main() {
  const start = performance.now();
  if (!isHookEnabled("session-flow", "agent_brief_check_enabled", false)) return;
  readStdin((raw) => {
    if (!raw) return;
    let payload;
    try {
      payload = JSON.parse(raw);
    } catch {
      return;
    }
    const verdict = decide(payload);
    if (!verdict) return;
    if (verdict.context) {
      process.stdout.write(
        JSON.stringify({
          hookSpecificOutput: { hookEventName: "PreToolUse", additionalContext: verdict.context },
        }),
      );
    }
    emitTelemetry(envelope(payload, verdict, performance.now() - start), process.env);
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main();
