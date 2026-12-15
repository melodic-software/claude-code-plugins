import { appendFileSync, existsSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const MODEL_PATTERN = /^[\w.:@[\]-]{1,100}$/u;
const CLOSED_TOKEN_PATTERN = /^[a-z0-9][a-z0-9_:-]{0,63}$/iu;
const SAFE_CREDENTIAL_PATTERN = /^[A-Z][A-Z0-9_]{0,99}$/u;
const SECRET_VALUE_PREFIXES = [/^sk-/iu, /^gh[pousr]_/u, /^github_pat_/u, /^AIza/u, /^xox[baprs]-/u, /^eyJ/u];
const MAX_MODELS = 8;
const ERROR_TYPE_ALLOWLIST = [
  ["authentication_error", "auth"],
  ["billing_error", "auth"],
  ["permission_error", "auth"],
  ["rate_limit_error", "rate-limit"],
  ["overloaded_error", "overloaded"],
  ["timeout_error", "overloaded"],
  ["api_error", "overloaded"],
];

function sanitizeToken(raw) {
  if (typeof raw !== "string") return "";
  const trimmed = raw.trim();
  return CLOSED_TOKEN_PATTERN.test(trimmed) ? trimmed : "";
}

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

function parseJsonlEntries(text) {
  const entries = [];
  for (const line of text.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed) continue;
    try {
      const parsed = JSON.parse(trimmed);
      if (parsed && typeof parsed === "object") entries.push(parsed);
    } catch {}
  }
  return entries;
}

function readExecutionMessages(filePath) {
  const target = String(filePath ?? "").trim();
  if (!target || !existsSync(target)) return { exists: false, messages: [] };
  let text;
  try {
    text = readFileSync(target, "utf8").trim();
  } catch {
    return { exists: true, messages: [] };
  }
  if (!text) return { exists: true, messages: [] };
  try {
    const parsed = JSON.parse(text);
    if (Array.isArray(parsed)) return { exists: true, messages: parsed };
    if (parsed && typeof parsed === "object") return { exists: true, messages: [parsed] };
  } catch {}
  return { exists: true, messages: parseJsonlEntries(text) };
}

function parseRecordJson(raw) {
  const text = String(raw ?? "").trim();
  if (!text) return null;
  try {
    const parsed = JSON.parse(text);
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

function extractUsageFields(usage) {
  if (!usage || typeof usage !== "object" || Array.isArray(usage)) return {};
  return {
    input: nonNegSafeIntString(usage.input_tokens ?? usage.input),
    output: nonNegSafeIntString(usage.output_tokens ?? usage.output),
    cacheRead: nonNegSafeIntString(usage.cache_read_input_tokens ?? usage.cacheRead),
    cacheCreation: nonNegSafeIntString(usage.cache_creation_input_tokens ?? usage.cacheCreation),
  };
}

function readLogUsage(logFilePath) {
  const target = String(logFilePath ?? "").trim();
  if (!target || !existsSync(target)) return {};
  try {
    const lines = readFileSync(target, "utf8").trim().split("\n");
    const last = JSON.parse(lines.at(-1));
    return extractUsageFields(last?.usage);
  } catch {
    return {};
  }
}

function collectModels(messages, lastResult) {
  const models = [];
  const seen = new Set();
  const pushModel = (name) => {
    const trimmed = String(name ?? "").trim();
    if (MODEL_PATTERN.test(trimmed) && !seen.has(trimmed) && models.length < MAX_MODELS) {
      seen.add(trimmed);
      models.push(trimmed);
    }
  };
  const modelUsage = lastResult?.modelUsage;
  if (modelUsage && typeof modelUsage === "object" && !Array.isArray(modelUsage)) {
    for (const key of Object.keys(modelUsage)) pushModel(key);
  }
  for (const msg of messages) {
    if (msg?.type === "system" && msg.subtype === "init" && typeof msg.model === "string") {
      pushModel(msg.model);
    }
  }
  return models;
}

function pickStopReason(lastResult, lastAssistant) {
  const subtype =
    typeof lastResult?.subtype === "string" && lastResult.subtype !== "success" ? lastResult.subtype : "";
  for (const candidate of [lastResult?.stop_reason, lastAssistant?.message?.stop_reason, subtype]) {
    const clean = sanitizeToken(candidate);
    if (clean) return clean;
  }
  return "";
}

function extractFromMessages(messages) {
  const lastResult = messages.findLast((msg) => msg?.type === "result") ?? null;
  const lastAssistant = messages.findLast((msg) => msg?.type === "assistant") ?? null;
  return {
    turns: nonNegIntString(lastResult?.num_turns),
    models: collectModels(messages, lastResult),
    stopReason: pickStopReason(lastResult, lastAssistant),
    durationMs: nonNegSafeIntString(lastResult?.duration_ms),
    costUsd: nonNegFloatString(lastResult?.total_cost_usd),
    usage: extractUsageFields(lastResult?.usage),
  };
}

function classFromStatus(status) {
  if (status === 401 || status === 402 || status === 403) return "auth";
  if (status === 429) return "rate-limit";
  if (status >= 500 && status < 600) return "overloaded";
  return "other";
}

function isMaxTurnsExceeded(last, maxTurns) {
  if (last.subtype === "error_max_turns") return true;
  if (last.subtype !== "success" || !/^\d{1,6}$/u.test(maxTurns)) return false;
  return Number.isInteger(last.num_turns) && last.num_turns > Number(maxTurns);
}

function matchErrorType(last) {
  const text = (Array.isArray(last.errors) ? last.errors : [])
    .map((value) => (typeof value === "string" ? value : JSON.stringify(value)))
    .join("\n");
  for (const [errorType, failureClass] of ERROR_TYPE_ALLOWLIST) {
    if (text.includes(`"type":"${errorType}"`)) return failureClass;
  }
  return "other";
}

function classifyFailure({ exists, messages }, { maxTurns = "", timedOut = false, installFailed = false } = {}) {
  if (!exists) return timedOut ? "timeout" : installFailed ? "install-failed" : "no-execution";
  const last = messages.at(-1);
  if (!last || typeof last !== "object") return timedOut ? "timeout" : "other";
  if (timedOut) return "timeout";
  if (typeof last.api_error_status === "number") return classFromStatus(last.api_error_status);
  if (isMaxTurnsExceeded(last, maxTurns)) return "max-turns";
  return matchErrorType(last);
}

function resolveTimedOut(env) {
  const startedAt = Number(env.STEP_STARTED_AT || Number.NaN);
  const budgetMinutes = Number(env.STEP_TIMEOUT_MINUTES || Number.NaN);
  return Number.isFinite(startedAt) && Number.isFinite(budgetMinutes) && Date.now() / 1000 - startedAt >= budgetMinutes * 60;
}

function resolveFailureClass(env, execution, record, taskResult) {
  const explicit =
    sanitizeToken(env.FAILURE_CLASS) || sanitizeToken(env.KNOWN_FAILURE_CLASS) || sanitizeToken(record?.failureClass);
  if (explicit || taskResult !== "failure") return explicit;
  return classifyFailure(execution, {
    maxTurns: String(env.MAX_TURNS ?? "").trim(),
    timedOut: resolveTimedOut(env),
    installFailed: env.INSTALL_OUTCOME === "failure",
  });
}

function extractModels(explicitModels, messageModels, record) {
  const list = [];
  const seen = new Set();
  const add = (value) => {
    const trimmed = String(value ?? "").trim();
    if (MODEL_PATTERN.test(trimmed) && !seen.has(trimmed) && list.length < MAX_MODELS) {
      seen.add(trimmed);
      list.push(trimmed);
    }
  };
  for (const part of String(explicitModels ?? "").split(",")) add(part);
  if (list.length === 0) {
    for (const model of messageModels) add(model);
  }
  if (list.length === 0 && Array.isArray(record?.models)) {
    for (const model of record.models) add(model);
  }
  return list.join(",");
}

export function extractTelemetryMeta(env) {
  const execution = readExecutionMessages(env.EXECUTION_FILE);
  const fromMessages = extractFromMessages(execution.messages);
  const logUsage = readLogUsage(env.LOG_FILE);
  const record = parseRecordJson(env.RECORD_JSON);
  const recordUsage = extractUsageFields(record?.usage);

  const laneId = sanitizeSlug(env.LANE_ID || env.LANE, "lane");
  const legId = sanitizeSlug(env.LEG_ID || env.JOB_ID, "leg");
  const rawAttempt = Number.parseInt(String(env.RUN_ATTEMPT ?? "1"), 10);
  const runAttempt = Number.isInteger(rawAttempt) && rawAttempt > 0 ? String(rawAttempt) : "1";

  const rawOutcome = String(env.OUTCOME ?? "failure").trim().toLowerCase();
  const taskResult =
    rawOutcome === "success" || rawOutcome === "skipped" || rawOutcome === "cancelled" ? rawOutcome : "failure";

  const failureClass = resolveFailureClass(env, execution, record, taskResult);

  const fileStem = `${laneId}-${legId}-${runAttempt}`;
  const pickUsage = (key) => logUsage[key] || recordUsage[key] || fromMessages.usage[key] || "";

  return {
    "lane-id": laneId,
    "leg-id": legId,
    "task-result": taskResult,
    "failure-class": failureClass,
    "fallback-reason": sanitizeToken(env.REPORT_FALLBACK_REASON) || sanitizeToken(env.FALLBACK_REASON),
    "stop-reason": sanitizeToken(env.STOP_REASON) || fromMessages.stopReason,
    credential: sanitizeCredential(env.CREDENTIAL) || sanitizeCredential(record?.credential?.secret),
    turns: nonNegIntString(env.TURNS_INPUT) || fromMessages.turns || nonNegIntString(record?.turns),
    models: extractModels(env.MODELS_INPUT, fromMessages.models, record),
    "duration-ms": nonNegSafeIntString(env.DURATION_MS) || fromMessages.durationMs || nonNegSafeIntString(record?.durationMs),
    "input-tokens": pickUsage("input"),
    "output-tokens": pickUsage("output"),
    "cache-read-tokens": pickUsage("cacheRead"),
    "cache-creation-tokens": pickUsage("cacheCreation"),
    "cost-usd": nonNegFloatString(env.COST_USD) || fromMessages.costUsd || nonNegFloatString(record?.costUsd),
    "artifact-name": `automation-otel-${fileStem}`,
    "file-stem": fileStem,
  };
}

export function writeGithubOutputs(outputs, outputFile) {
  const lines = Object.entries(outputs).map(([key, value]) => `${key}=${String(value).replace(/[\r\n]/gu, "")}`);
  appendFileSync(outputFile, `${lines.join("\n")}\n`, "utf8");
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const outputFile = (process.env.GITHUB_OUTPUT ?? "").trim();
  if (!outputFile) {
    console.error("report-lane-otel/extract: GITHUB_OUTPUT is required");
    process.exit(1);
  }
  writeGithubOutputs(extractTelemetryMeta(process.env), outputFile);
}
