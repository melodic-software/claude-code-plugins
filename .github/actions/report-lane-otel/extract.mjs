import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import {
  classifyFailure,
  extractModels as extractMessageModels,
  extractMessagesUsage,
  extractStopReason,
  parseExecutionMessages,
  readUsageObject,
  sanitizeClosedToken,
  USAGE_KEYS,
} from "../../scripts/lib/claude-execution-log.mjs";
import { setOutputs } from "../../scripts/lib/step-runtime.mjs";

const MODEL_PATTERN = /^[\w.:@[\]-]{1,100}$/u;
const SAFE_CREDENTIAL_PATTERN = /^[A-Z][A-Z0-9_]{0,99}$/u;
const SECRET_VALUE_PREFIXES = [
  /^sk-/iu,
  /^gh[pousr]_/u,
  /^github_pat_/u,
  /^AIza/u,
  /^xox[baprs]-/u,
  /^eyJ/u,
];
const MAX_MODELS = 8;

function sanitizeCredential(raw) {
  if (typeof raw !== "string") return "";
  const trimmed = raw.trim();
  if (!SAFE_CREDENTIAL_PATTERN.test(trimmed)) return "";
  if (SECRET_VALUE_PREFIXES.some((pattern) => pattern.test(trimmed))) return "";
  return trimmed;
}

function sanitizeSlug(raw, fallback) {
  const slug = String(raw ?? "")
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9._-]+/gu, "-")
    .replace(/^-+|-+$/gu, "")
    .slice(0, 80);
  return slug || fallback;
}

function nonNegIntString(raw) {
  if (typeof raw === "number") {
    return Number.isInteger(raw) && raw >= 0 ? String(raw) : "";
  }
  const trimmed = String(raw ?? "").trim();
  return /^\d{1,6}$/u.test(trimmed) ? trimmed : "";
}

function nonNegSafeIntString(raw) {
  if (typeof raw === "number") {
    return Number.isSafeInteger(raw) && raw >= 0 ? String(raw) : "";
  }
  if (typeof raw === "string") {
    const trimmed = raw.trim();
    if (/^\d{1,15}$/u.test(trimmed)) {
      const parsed = Number(trimmed);
      return Number.isSafeInteger(parsed) && parsed >= 0 ? String(parsed) : "";
    }
  }
  return "";
}

function nonNegFloatString(raw) {
  if (typeof raw === "number") {
    return Number.isFinite(raw) && raw >= 0 ? String(raw) : "";
  }
  if (typeof raw === "string") {
    const trimmed = raw.trim();
    if (/^\d+(?:\.\d+)?$/u.test(trimmed)) {
      const parsed = Number(trimmed);
      return Number.isFinite(parsed) && parsed >= 0 ? trimmed : "";
    }
  }
  return "";
}

function readExecutionMessages(filePath) {
  const target = String(filePath ?? "").trim();
  if (!target || !existsSync(target)) return { exists: false, messages: [] };
  let text;
  try {
    text = readFileSync(target, "utf8");
  } catch {
    return { exists: true, messages: [] };
  }
  return { exists: true, messages: parseExecutionMessages(text) };
}

function formatUsageStrings(usage) {
  if (!usage) return {};
  const out = {};
  for (const [key] of USAGE_KEYS) {
    const value = nonNegSafeIntString(usage[key]);
    if (value !== "") out[key] = value;
  }
  return out;
}

function readLogUsage(logFilePath) {
  const target = String(logFilePath ?? "").trim();
  if (!target || !existsSync(target)) return {};
  try {
    const lines = readFileSync(target, "utf8").trim().split("\n");
    const last = JSON.parse(lines.at(-1));
    return formatUsageStrings(readUsageObject(last?.usage));
  } catch {
    return {};
  }
}

function uniqueModels(names) {
  const matching = names.map((name) => name.trim()).filter((name) => MODEL_PATTERN.test(name));
  return [...new Set(matching)].slice(0, MAX_MODELS);
}

function extractFromMessages(messages) {
  const lastResult = messages.findLast((msg) => msg?.type === "result") ?? null;
  return {
    turns: nonNegIntString(lastResult?.num_turns),
    models: uniqueModels(extractMessageModels(messages, { order: "usage-first" })),
    stopReason: extractStopReason(messages),
    durationMs: nonNegSafeIntString(lastResult?.duration_ms),
    costUsd: nonNegFloatString(lastResult?.total_cost_usd),
    usage: formatUsageStrings(extractMessagesUsage(messages)),
  };
}

function resolveFailureClass(env, execution, taskResult) {
  const explicit = sanitizeClosedToken(env.KNOWN_FAILURE_CLASS);
  if (explicit || taskResult !== "failure") return explicit;
  return classifyFailure(execution.messages, {
    exists: execution.exists,
    maxTurns: String(env.MAX_TURNS ?? "").trim(),
    detectCreditStop: false,
  });
}

function extractModels(explicitModels, messageModels) {
  const explicit = uniqueModels(String(explicitModels ?? "").split(","));
  return (explicit.length > 0 ? explicit : messageModels).join(",");
}

const OPTION_ENV_MAP = [
  ["execution-file", "EXECUTION_FILE"],
  ["log-file", "LOG_FILE"],
  ["lane-id", "LANE_ID"],
  ["leg-id", "LEG_ID"],
  ["credential", "CREDENTIAL"],
  ["handoff", "HANDOFF"],
  ["handoff-reason", "HANDOFF_REASON"],
  ["known-failure-class", "KNOWN_FAILURE_CLASS"],
  ["max-turns", "MAX_TURNS"],
  ["turns", "TURNS_INPUT"],
  ["models", "MODELS_INPUT"],
  ["fallback-reason", "FALLBACK_REASON"],
];

function resolveOptionsEnv(rawEnv) {
  const raw = String(rawEnv.OPTIONS_JSON ?? "").trim();
  if (!raw || raw === "{}") return rawEnv;
  const parsed = JSON.parse(raw);
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("options-json must be a JSON object");
  }
  const merged = { ...rawEnv };
  for (const [key, envVar] of OPTION_ENV_MAP) {
    if ((merged[envVar] ?? "") !== "") continue;
    if (Object.hasOwn(parsed, key) && parsed[key] !== undefined && parsed[key] !== null) {
      merged[envVar] = String(parsed[key]);
    }
  }
  return merged;
}

function sanitizeBoolString(raw) {
  const trimmed = String(raw ?? "")
    .trim()
    .toLowerCase();
  return trimmed === "true" || trimmed === "false" ? trimmed : "";
}

export function extractTelemetryMeta(rawEnv) {
  const env = resolveOptionsEnv(rawEnv);
  const execution = readExecutionMessages(env.EXECUTION_FILE);
  const fromMessages = extractFromMessages(execution.messages);
  const logUsage = readLogUsage(env.LOG_FILE);

  const laneId = sanitizeSlug(env.LANE_ID || env.LANE, "lane");
  const legId = sanitizeSlug(env.LEG_ID || env.JOB_ID, "leg");
  const rawAttempt = Number.parseInt(String(env.RUN_ATTEMPT ?? "1"), 10);
  const runAttempt = Number.isInteger(rawAttempt) && rawAttempt > 0 ? String(rawAttempt) : "1";

  const rawOutcome = String(env.OUTCOME ?? "failure")
    .trim()
    .toLowerCase();
  const taskResult =
    rawOutcome === "success" || rawOutcome === "skipped" || rawOutcome === "cancelled"
      ? rawOutcome
      : "failure";

  const failureClass = resolveFailureClass(env, execution, taskResult);

  const fileStem = `${laneId}-${legId}-${runAttempt}`;
  const pickUsage = (key) => logUsage[key] || fromMessages.usage[key] || "";

  return {
    "lane-id": laneId,
    "leg-id": legId,
    "task-result": taskResult,
    "failure-class": failureClass,
    handoff: sanitizeBoolString(env.HANDOFF),
    "handoff-reason": sanitizeClosedToken(env.HANDOFF_REASON),
    "fallback-reason": sanitizeClosedToken(env.FALLBACK_REASON),
    "stop-reason": fromMessages.stopReason,
    credential: sanitizeCredential(env.CREDENTIAL),
    turns: nonNegIntString(env.TURNS_INPUT) || fromMessages.turns,
    "max-turns": nonNegIntString(env.MAX_TURNS),
    models: extractModels(env.MODELS_INPUT, fromMessages.models),
    "duration-ms": fromMessages.durationMs,
    "input-tokens": pickUsage("input"),
    "output-tokens": pickUsage("output"),
    "cache-read-tokens": pickUsage("cacheRead"),
    "cache-creation-tokens": pickUsage("cacheCreation"),
    "cost-usd": fromMessages.costUsd,
    "artifact-name": `automation-otel-${fileStem}`,
    "file-stem": fileStem,
  };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const outputFile = (process.env.GITHUB_OUTPUT ?? "").trim();
  if (!outputFile) {
    console.error("report-lane-otel/extract: GITHUB_OUTPUT is required");
    process.exit(1);
  }
  setOutputs(extractTelemetryMeta(process.env), outputFile);
}
