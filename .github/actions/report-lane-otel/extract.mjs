import { appendFileSync, existsSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const MODEL_PATTERN = /^[\w.:@[\]-]{1,100}$/u;
const CLOSED_TOKEN_PATTERN = /^[a-z0-9][a-z0-9_:-]{0,63}$/iu;
const SAFE_CREDENTIAL_PATTERN = /^[A-Z][A-Z0-9_]{0,99}$/u;
const SECRET_VALUE_PREFIXES = [/^sk-/iu, /^gh[pousr]_/u, /^github_pat_/u, /^AIza/u, /^xox[baprs]-/u, /^eyJ/u];
const MAX_MODELS = 8;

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

function readExecutionMessages(filePath) {
  const target = String(filePath ?? "").trim();
  if (!target || !existsSync(target)) return [];
  let text;
  try {
    text = readFileSync(target, "utf8").trim();
  } catch {
    return [];
  }
  if (!text) return [];
  try {
    const parsed = JSON.parse(text);
    if (Array.isArray(parsed)) return parsed;
    if (parsed && typeof parsed === "object") return [parsed];
  } catch {}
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

function extractFromMessages(messages) {
  let lastResult = null;
  let lastAssistant = null;
  const initModels = [];
  for (const msg of messages) {
    if (!msg || typeof msg !== "object") continue;
    if (msg.type === "result") lastResult = msg;
    if (msg.type === "assistant") lastAssistant = msg;
    if (msg.type === "system" && msg.subtype === "init" && typeof msg.model === "string") {
      const m = msg.model.trim();
      if (MODEL_PATTERN.test(m)) initModels.push(m);
    }
  }
  const turns = nonNegIntString(lastResult?.num_turns);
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
  for (const model of initModels) pushModel(model);

  const subtype =
    typeof lastResult?.subtype === "string" && lastResult.subtype !== "success" ? lastResult.subtype : "";
  let stopReason = "";
  for (const candidate of [lastResult?.stop_reason, lastAssistant?.message?.stop_reason, subtype]) {
    const clean = sanitizeToken(candidate);
    if (clean) {
      stopReason = clean;
      break;
    }
  }
  return { turns, models, stopReason };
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
  const messages = readExecutionMessages(env.EXECUTION_FILE);
  const fromMessages = extractFromMessages(messages);
  const record = parseRecordJson(env.RECORD_JSON);

  const laneId = sanitizeSlug(env.LANE_ID || env.LANE, "lane");
  const legId = sanitizeSlug(env.LEG_ID || env.JOB_ID, "leg");
  const rawAttempt = Number.parseInt(String(env.RUN_ATTEMPT ?? "1"), 10);
  const runAttempt = Number.isInteger(rawAttempt) && rawAttempt > 0 ? String(rawAttempt) : "1";

  const rawOutcome = String(env.OUTCOME ?? "failure").trim().toLowerCase();
  const taskResult =
    rawOutcome === "success" || rawOutcome === "skipped" || rawOutcome === "cancelled" ? rawOutcome : "failure";

  const turns = nonNegIntString(env.TURNS_INPUT) || fromMessages.turns || nonNegIntString(record?.turns);
  const models = extractModels(env.MODELS_INPUT, fromMessages.models, record);
  const stopReason = sanitizeToken(env.STOP_REASON) || fromMessages.stopReason;
  const failureClass = sanitizeToken(env.FAILURE_CLASS) || sanitizeToken(env.KNOWN_FAILURE_CLASS);
  const fallbackReason = sanitizeToken(env.REPORT_FALLBACK_REASON) || sanitizeToken(env.FALLBACK_REASON);
  const credential = sanitizeCredential(env.CREDENTIAL) || sanitizeCredential(record?.credential?.secret);
  const fileStem = `${laneId}-${legId}-${runAttempt}`;

  return {
    "lane-id": laneId,
    "leg-id": legId,
    "task-result": taskResult,
    "failure-class": failureClass,
    "fallback-reason": fallbackReason,
    "stop-reason": stopReason,
    credential,
    turns,
    models,
    "artifact-name": `factory-otel-${fileStem}`,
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
