#!/usr/bin/env node
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, dirname, isAbsolute, join, resolve } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import {
  extractMessagesUsage,
  extractModels,
  extractStopReason,
  mergeUsage,
  parseExecutionMessages,
  sanitizeClosedToken,
} from "../lib/claude-execution-log.mjs";
import { collectRuns, readJson } from "./eval-handoff.mjs";

const OUTCOMES = new Set(["success", "failure", "timeout", "skip", "cancellation"]);
const EFFORT_LEVELS = new Set(["low", "medium", "high", "xhigh", "max", "unset", "default"]);
const TASK_RESULTS = new Map([
  ["skip", "skipped"],
  ["cancellation", "cancelled"],
  ["success", "success"],
]);

const emptyUsage = () => ({ input: 0, output: 0, cacheRead: 0, cacheCreation: 0 });

function nonNegNumber(value) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0 ? value : null;
}

function nonNegInt(value) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0
    ? Math.round(value)
    : null;
}

function parseOptionalInt(raw) {
  const trimmed = String(raw ?? "").trim();
  if (!/^\d{1,6}$/u.test(trimmed)) return null;
  const parsed = Number.parseInt(trimmed, 10);
  return Number.isSafeInteger(parsed) && parsed >= 0 ? parsed : null;
}

function parseOptionalBool(raw) {
  const trimmed = String(raw ?? "")
    .trim()
    .toLowerCase();
  if (trimmed === "true") return true;
  if (trimmed === "false") return false;
  return null;
}

export function sanitizeEffort(raw) {
  if (typeof raw !== "string") return "";
  const trimmed = raw.trim();
  return EFFORT_LEVELS.has(trimmed) ? trimmed : "";
}

function readEffortFromResults(resultPaths) {
  for (const filePath of resultPaths) {
    try {
      const value = sanitizeEffort(readFileSync(join(dirname(filePath), "effort"), "utf8"));
      if (value && value !== "unset") return value;
    } catch {}
  }
  return "";
}

function resolveEffort(env, resultPaths) {
  const fromEnv = sanitizeEffort(env.CLAUDE_CODE_EFFORT_LEVEL);
  if (fromEnv && fromEnv !== "unset") return fromEnv;
  const fromOption = sanitizeEffort(env.EFFORT);
  if (fromOption && fromOption !== "unset") return fromOption;
  return readEffortFromResults(resultPaths) || "unset";
}

function sha256Hex(input, length) {
  const hex = createHash("sha256").update(input).digest("hex").slice(0, length);
  return /^0+$/.test(hex) ? `${"0".repeat(length - 1)}1` : hex;
}

function readTraceStats(tracePath) {
  const usage = emptyUsage();
  let text;
  try {
    text = readFileSync(tracePath, "utf8");
  } catch {
    return { usage, hasUsage: false, models: [], stopReason: "" };
  }
  const entries = parseExecutionMessages(text);
  const models = extractModels(entries, { order: "init-first", sortModelUsage: true });
  const stopReason = extractStopReason(entries);
  const extracted = extractMessagesUsage(entries, { round: true });
  const hasUsage = extracted !== null && mergeUsage(usage, extracted, { round: true });
  return { usage, hasUsage, models, stopReason };
}

function pickResultFile(dir) {
  const primary = join(dir, "results.json");
  if (existsSync(primary)) return primary;
  const alt = join(dir, "aggregate-result.json");
  return existsSync(alt) ? alt : primary;
}

function resolveResultPaths(env) {
  if (typeof env.RESULTS === "string" && env.RESULTS.trim() !== "") {
    return env.RESULTS.split("\n")
      .map((line) => line.trim())
      .filter(Boolean);
  }
  const out = (env.OUT ?? "").trim();
  if (!out) return [];
  if (env.MODE === "pass") return [pickResultFile(out)];
  const paths = [];
  for (const line of (env.SUITES ?? "").split("\n")) {
    const [dir] = line.split("\t");
    if (dir) paths.push(pickResultFile(join(out, basename(dir))));
  }
  return paths;
}

function normalizeOutcome(raw) {
  const value = String(raw ?? "")
    .trim()
    .toLowerCase();
  if (value === "skipped") return "skip";
  if (value === "cancelled") return "cancellation";
  return OUTCOMES.has(value) ? value : "failure";
}

function readRunTrace(run, baseDir, needUsage, usage, modelSet) {
  const rawTrace = typeof run?.tracePath === "string" ? run.tracePath.trim() : "";
  if (!rawTrace) return "";
  const tracePath = isAbsolute(rawTrace) ? rawTrace : resolve(baseDir, rawTrace);
  if (!existsSync(tracePath)) return "";
  const stats = readTraceStats(tracePath);
  if (needUsage && stats.hasUsage) mergeUsage(usage, stats.usage, { round: true });
  for (const m of stats.models) modelSet.add(m);
  return stats.stopReason;
}

function collectCaseMaxTurns(doc) {
  const caps = [];
  for (const kase of Array.isArray(doc.cases) ? doc.cases : []) {
    const cap = nonNegInt(kase?.maxTurns);
    if (cap !== null && cap > 0) caps.push(cap);
  }
  if (caps.length === 0) {
    const fallback = nonNegInt(doc.suite?.maxTurns ?? doc.maxTurns);
    if (fallback !== null && fallback > 0) caps.push(fallback);
  }
  return caps;
}

function pickStopReason(current, candidate) {
  return candidate && (!current || candidate !== "end_turn") ? candidate : current;
}

function addTrimmedModel(modelSet, value) {
  if (typeof value === "string" && value.trim()) modelSet.add(value.trim());
}

function summarizeResultRuns({ runs, baseDir, docHasUsage, usage, modelSet }) {
  let runCostSum = 0;
  let runDurationMsSum = 0;
  let runTurns = null;
  let stopReason = "";
  for (const run of runs) {
    runCostSum += nonNegNumber(run?.costUsd) ?? 0;
    runDurationMsSum += (nonNegNumber(run?.durationSeconds) ?? 0) * 1000;
    const t = nonNegInt(run?.turns);
    if (t !== null) runTurns = (runTurns ?? 0) + t;
    const runHasUsage = !docHasUsage && mergeUsage(usage, run?.usage, { round: true });
    const traceStop = readRunTrace(run, baseDir, !docHasUsage && !runHasUsage, usage, modelSet);
    stopReason = pickStopReason(stopReason, traceStop);
  }
  return { runCostSum, runDurationMsSum, runTurns, stopReason };
}

function summarizeResultFile(filePath, usage, modelSet) {
  const doc = readJson(filePath);
  if (!doc || typeof doc !== "object") {
    return { costUsd: 0, durationMs: 0, turns: null, caseMaxTurns: [], stopReason: "" };
  }
  const docCost = nonNegNumber(doc.costUsd);
  const docDuration = nonNegNumber(doc.durationSeconds);
  const caseMaxTurns = collectCaseMaxTurns(doc);
  const docHasUsage = mergeUsage(usage, doc.usage, { round: true });
  addTrimmedModel(modelSet, doc.suite?.modelOverride);
  addTrimmedModel(modelSet, doc.suite?.judgeModel);
  const { runCostSum, runDurationMsSum, runTurns, stopReason } = summarizeResultRuns({
    runs: collectRuns(doc),
    baseDir: dirname(filePath),
    docHasUsage,
    usage,
    modelSet,
  });
  return {
    costUsd: docCost ?? runCostSum,
    durationMs: docDuration === null ? runDurationMsSum : docDuration * 1000,
    turns: runTurns,
    caseMaxTurns,
    stopReason,
  };
}

function positiveIntOr(raw, fallback) {
  const parsed = Number.parseInt(String(raw ?? fallback), 10);
  return Number.isInteger(parsed) && parsed > 0 ? parsed : fallback;
}

function otlpAttributes(entries) {
  return entries.map(([key, value]) => {
    if (typeof value === "boolean") return { key, value: { boolValue: value } };
    if (typeof value === "number") {
      return Number.isInteger(value)
        ? { key, value: { intValue: String(value) } }
        : { key, value: { doubleValue: value } };
    }
    return { key, value: { stringValue: String(value) } };
  });
}

export function buildEvalSpanRecord(record, now = new Date()) {
  const endMs = now.getTime();
  const durationMs = nonNegNumber(record.durationMs) ?? 0;
  const startMs = Math.max(0, endMs - durationMs);
  const attrs = [
    ["cicd.pipeline.name", "plugin-eval"],
    ["cicd.pipeline.task.name", record.lane],
    ["cicd.pipeline.run.id", String(record.runId)],
    ["cicd.pipeline.task.run.result", TASK_RESULTS.get(record.outcome) ?? "failure"],
    ["cicd.pipeline.stage", record.stage],
    ["gen_ai.system", "anthropic"],
  ];
  const optionalAttrs = [
    ["gen_ai.request.model", Array.isArray(record.models) ? record.models[0] : ""],
    ["gen_ai.request.effort", record.effort],
    ["automation.credential.name", record.credential?.secret],
    ["gen_ai.response.finish_reason", record.stopReason],
    ["automation.fallback.reason", record.fallbackReason],
  ];
  for (const [key, value] of optionalAttrs) {
    if (value) attrs.push([key, value]);
  }
  if (record.usage) {
    attrs.push(["gen_ai.usage.input_tokens", record.usage.input]);
    attrs.push(["gen_ai.usage.output_tokens", record.usage.output]);
    attrs.push(["gen_ai.usage.cache_read.input_tokens", record.usage.cacheRead]);
    attrs.push(["gen_ai.usage.cache_creation.input_tokens", record.usage.cacheCreation]);
  }
  return {
    resourceSpans: [
      {
        resource: {
          attributes: [{ key: "service.name", value: { stringValue: "automation-core" } }],
        },
        scopeSpans: [
          {
            scope: { name: "automation-core" },
            spans: [
              {
                traceId: record.traceId,
                spanId: record.spanId,
                name: `automation.${record.stage}.${record.lane}`,
                kind: 1,
                startTimeUnixNano: `${Math.trunc(startMs)}000000`,
                endTimeUnixNano: `${Math.trunc(endMs)}000000`,
                attributes: otlpAttributes(attrs),
                status: {
                  code: record.outcome === "failure" || record.outcome === "timeout" ? 2 : 1,
                },
              },
            ],
          },
        ],
      },
    ],
  };
}

function aggregateEvalResultFiles(resultPaths, usage, modelSet) {
  let totalCostUsd = 0;
  let totalDurationMs = 0;
  let totalTurns = null;
  const collectedMaxTurns = [];
  let detectedStopReason = "";
  for (const filePath of resultPaths) {
    const summary = summarizeResultFile(filePath, usage, modelSet);
    totalCostUsd += summary.costUsd;
    totalDurationMs += summary.durationMs;
    if (summary.turns !== null) totalTurns = (totalTurns ?? 0) + summary.turns;
    collectedMaxTurns.push(...summary.caseMaxTurns);
    detectedStopReason = pickStopReason(detectedStopReason, summary.stopReason);
  }
  return { totalCostUsd, totalDurationMs, totalTurns, collectedMaxTurns, detectedStopReason };
}

function optionalTelemetryFields(env, { totalTurns, collectedMaxTurns, detectedStopReason }) {
  const failureClass = sanitizeClosedToken(env.FAILURE_CLASS);
  const maxTurns =
    parseOptionalInt(env.MAX_TURNS) ??
    (collectedMaxTurns.length > 0 ? Math.max(...collectedMaxTurns) : null);
  const handoff = parseOptionalBool(env.HANDOFF);
  const handoffReason = sanitizeClosedToken(env.HANDOFF_REASON);
  const fallbackReason = sanitizeClosedToken(env.FALLBACK_REASON);
  const stopReason = sanitizeClosedToken(env.STOP_REASON) || detectedStopReason;
  return {
    ...(failureClass ? { failureClass } : {}),
    ...(handoff === null ? {} : { handoff }),
    ...(handoffReason ? { handoffReason } : {}),
    ...(fallbackReason ? { fallbackReason } : {}),
    ...(stopReason ? { stopReason } : {}),
    ...(totalTurns === null ? {} : { turns: totalTurns }),
    ...(maxTurns === null ? {} : { maxTurns }),
  };
}

function parseTelemetryIdentity(env) {
  const mode = (env.MODE ?? "suite").trim() || "suite";
  const leg = (env.LEG ?? "key").trim() === "subscription" ? "subscription" : "key";
  const pass = (env.PASS ?? "").trim();
  const lane = (env.LANE ?? "").trim() || "plugin-eval";
  const legId = `${pass || mode}-${leg}`;
  const safeRunId = positiveIntOr(env.RUN_ID, 1);
  const safeRunAttempt = positiveIntOr(env.RUN_ATTEMPT, 1);
  const jobId = (env.JOB_ID ?? "run-eval").trim() || "run-eval";
  const secretName = leg === "key" ? "EVALS_CLAUDE_API_KEY" : "EVALS_CLAUDE_CODE_OAUTH_TOKEN";
  const credentialKind = leg === "key" ? "api-key" : "oauth-token";
  const traceId = sha256Hex(`lane-outcome:${safeRunId}:${safeRunAttempt}`, 32);
  const spanId = sha256Hex(`${traceId}:${jobId}:${lane}:${legId}:${secretName}`, 16);
  return { lane, legId, safeRunId, safeRunAttempt, secretName, credentialKind, traceId, spanId };
}

export function buildEvalTelemetryRecord(env, now = new Date()) {
  const { lane, legId, safeRunId, safeRunAttempt, secretName, credentialKind, traceId, spanId } =
    parseTelemetryIdentity(env);
  const usage = emptyUsage();
  const modelSet = new Set();
  const resultPaths = resolveResultPaths(env);
  const totals = aggregateEvalResultFiles(resultPaths, usage, modelSet);
  if (modelSet.size === 0) {
    addTrimmedModel(modelSet, env.EVAL_MODEL);
    addTrimmedModel(modelSet, env.EVAL_JUDGE_MODEL);
  }
  const optional = optionalTelemetryFields(env, totals);
  const effort = resolveEffort(env, resultPaths);
  const repository = (env.REPOSITORY ?? "").trim();

  return {
    schemaVersion: 1,
    kind: "lane-outcome",
    recordedAt: now.toISOString(),
    lane,
    stage: "evals",
    legId,
    outcome: normalizeOutcome(env.OUTCOME),
    effort,
    ...optional,
    traceId,
    spanId,
    runId: safeRunId,
    runAttempt: safeRunAttempt,
    durationMs: Math.round(totals.totalDurationMs),
    models: [...modelSet].slice(0, 8),
    usage,
    costUsd: Number(totals.totalCostUsd.toFixed(6)),
    credential: {
      role: "EVALS",
      kind: credentialKind,
      secret: secretName,
    },
    ...(repository ? { repository } : {}),
  };
}

export function writeEvalTelemetry(env, now = new Date()) {
  const outFile = (env.OUT_FILE ?? "").trim();
  if (!outFile) throw new Error("OUT_FILE is required");
  const record = buildEvalTelemetryRecord(env, now);
  const span = buildEvalSpanRecord(record, now);
  mkdirSync(dirname(outFile), { recursive: true });
  writeFileSync(outFile, `${JSON.stringify(span)}\n${JSON.stringify(record)}\n`, "utf8");
  return record;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === resolve(process.argv[1])) {
  try {
    writeEvalTelemetry(process.env);
  } catch (error) {
    console.error(`emit-eval-otel: ${error.message}`);
    process.exit(1);
  }
}
