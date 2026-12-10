#!/usr/bin/env node
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, dirname, isAbsolute, join, resolve } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const OUTCOMES = new Set(["success", "failure", "timeout", "skip", "cancellation"]);

function nonNegNumber(value) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0 ? value : null;
}

function nonNegInt(value) {
  return typeof value === "number" && Number.isFinite(value) && value >= 0 ? Math.round(value) : null;
}

function sha256Hex(input, length) {
  const hex = createHash("sha256").update(input).digest("hex").slice(0, length);
  return /^0+$/.test(hex) ? `${"0".repeat(length - 1)}1` : hex;
}

function readJson(filePath) {
  try {
    return JSON.parse(readFileSync(filePath, "utf8"));
  } catch {
    return null;
  }
}

function parseJsonLines(text) {
  const entries = [];
  for (const rawLine of text.split("\n")) {
    const trimmed = rawLine.trim();
    if (!trimmed) continue;
    try {
      const parsed = JSON.parse(trimmed);
      if (parsed && typeof parsed === "object") entries.push(parsed);
    } catch {}
  }
  return entries;
}

function addModelUsage(target, modelUsage, models) {
  if (!modelUsage || typeof modelUsage !== "object" || Array.isArray(modelUsage)) return false;
  let added = false;
  for (const name of Object.keys(modelUsage).sort((a, b) => a.localeCompare(b))) {
    const trimmed = name.trim();
    if (trimmed) models.push(trimmed);
    if (addUsageObj(target, modelUsage[name])) added = true;
  }
  return added;
}

function readTraceStats(tracePath) {
  const usage = { input: 0, output: 0, cacheRead: 0 };
  const models = [];
  let text;
  try {
    text = readFileSync(tracePath, "utf8");
  } catch {
    return { usage, hasUsage: false, models };
  }
  let lastResult = null;
  const assistantUsage = { input: 0, output: 0, cacheRead: 0 };
  let sawAssistantUsage = false;
  for (const entry of parseJsonLines(text)) {
    if (entry.type === "system" && entry.subtype === "init" && typeof entry.model === "string" && entry.model.trim()) {
      models.push(entry.model.trim());
    }
    if (entry.type === "result") {
      lastResult = entry;
    }
    if (entry.type === "assistant" && entry.message?.usage && typeof entry.message.usage === "object") {
      if (addUsageObj(assistantUsage, entry.message.usage)) sawAssistantUsage = true;
    }
  }
  if (lastResult) {
    if (addModelUsage(usage, lastResult.modelUsage, models)) {
      return { usage, hasUsage: true, models };
    }
    if (addUsageObj(usage, lastResult.usage)) {
      return { usage, hasUsage: true, models };
    }
  }
  if (sawAssistantUsage) {
    return { usage: assistantUsage, hasUsage: true, models };
  }
  return { usage, hasUsage: false, models };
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
  const value = String(raw ?? "").trim().toLowerCase();
  if (value === "skipped") return "skip";
  if (value === "cancelled") return "cancellation";
  return OUTCOMES.has(value) ? value : "failure";
}

function addUsageObj(target, source) {
  if (!source || typeof source !== "object") return false;
  const input = nonNegInt(source.input ?? source.input_tokens ?? source.inputTokens);
  const output = nonNegInt(source.output ?? source.output_tokens ?? source.outputTokens);
  const cacheRead = nonNegInt(
    source.cacheRead ?? source.cache_read_input_tokens ?? source.cacheReadInputTokens ?? source.cacheReadTokens,
  );
  if (input === null && output === null && cacheRead === null) return false;
  target.input += input ?? 0;
  target.output += output ?? 0;
  target.cacheRead += cacheRead ?? 0;
  return true;
}

function readRunTrace(run, baseDir, needUsage, usage, modelSet) {
  const rawTrace = typeof run?.tracePath === "string" ? run.tracePath.trim() : "";
  if (!rawTrace) return;
  const tracePath = isAbsolute(rawTrace) ? rawTrace : resolve(baseDir, rawTrace);
  if (!existsSync(tracePath)) return;
  const stats = readTraceStats(tracePath);
  if (needUsage && stats.hasUsage) {
    usage.input += stats.usage.input;
    usage.output += stats.usage.output;
    usage.cacheRead += stats.usage.cacheRead;
  }
  for (const m of stats.models) modelSet.add(m);
}

function collectRuns(doc) {
  const allRuns = [];
  for (const kase of Array.isArray(doc.cases) ? doc.cases : []) {
    for (const runs of Object.values(kase?.arms ?? {})) {
      if (Array.isArray(runs)) allRuns.push(...runs);
    }
  }
  return allRuns;
}

function summarizeResultFile(filePath, usage, modelSet) {
  const doc = readJson(filePath);
  if (!doc || typeof doc !== "object") {
    return { costUsd: 0, durationMs: 0, turns: null };
  }

  const baseDir = dirname(filePath);
  const docCost = nonNegNumber(doc.costUsd);
  const docDuration = nonNegNumber(doc.durationSeconds);
  const docHasUsage = addUsageObj(usage, doc.usage);
  if (typeof doc.suite?.modelOverride === "string" && doc.suite.modelOverride.trim()) {
    modelSet.add(doc.suite.modelOverride.trim());
  }
  if (typeof doc.suite?.judgeModel === "string" && doc.suite.judgeModel.trim()) {
    modelSet.add(doc.suite.judgeModel.trim());
  }

  let runCostSum = 0;
  let runDurationMsSum = 0;
  let runTurns = null;
  for (const run of collectRuns(doc)) {
    runCostSum += nonNegNumber(run?.costUsd) ?? 0;
    runDurationMsSum += (nonNegNumber(run?.durationSeconds) ?? 0) * 1000;
    const t = nonNegInt(run?.turns);
    if (t !== null) runTurns = (runTurns ?? 0) + t;
    const runHasUsage = !docHasUsage && addUsageObj(usage, run?.usage);
    readRunTrace(run, baseDir, !docHasUsage && !runHasUsage, usage, modelSet);
  }

  return {
    costUsd: docCost !== null ? docCost : runCostSum,
    durationMs: docDuration !== null ? docDuration * 1000 : runDurationMsSum,
    turns: runTurns,
  };
}

function positiveIntOr(raw, fallback) {
  const parsed = Number.parseInt(String(raw ?? fallback), 10);
  return Number.isInteger(parsed) && parsed > 0 ? parsed : fallback;
}

export function buildEvalTelemetryRecord(env, now = new Date()) {
  const mode = (env.MODE ?? "suite").trim() || "suite";
  const leg = (env.LEG ?? "key").trim() === "subscription" ? "subscription" : "key";
  const pass = (env.PASS ?? "").trim();
  const legId = `${pass || mode}-${leg}`;
  const safeRunId = positiveIntOr(env.RUN_ID, 1);
  const safeRunAttempt = positiveIntOr(env.RUN_ATTEMPT, 1);
  const jobId = (env.JOB_ID ?? "run-eval").trim() || "run-eval";
  const secretName = leg === "key" ? "EVALS_CLAUDE_API_KEY" : "EVALS_CLAUDE_CODE_OAUTH_TOKEN";
  const credentialKind = leg === "key" ? "api-key" : "oauth-token";

  const traceId = sha256Hex(`lane-outcome:${safeRunId}:${safeRunAttempt}`, 32);
  const spanId = sha256Hex(`${traceId}:${jobId}:plugin-eval:${legId}:${secretName}`, 16);

  const usage = { input: 0, output: 0, cacheRead: 0 };
  const modelSet = new Set();
  const configuredModel = (env.MODEL ?? "").trim() || (env.EVAL_MODEL ?? "").trim();
  if (configuredModel) modelSet.add(configuredModel);
  const judgeModel = (env.EVAL_JUDGE_MODEL ?? "").trim();
  if (judgeModel) modelSet.add(judgeModel);

  let totalCostUsd = 0;
  let totalDurationMs = 0;
  let totalTurns = null;
  for (const filePath of resolveResultPaths(env)) {
    const summary = summarizeResultFile(filePath, usage, modelSet);
    totalCostUsd += summary.costUsd;
    totalDurationMs += summary.durationMs;
    if (summary.turns !== null) totalTurns = (totalTurns ?? 0) + summary.turns;
  }

  const failureClass = (env.FAILURE_CLASS ?? "").trim();
  const repository = (env.REPOSITORY ?? "").trim();

  return {
    schemaVersion: 1,
    kind: "lane-outcome",
    recordedAt: now.toISOString(),
    lane: "plugin-eval",
    stage: "evals",
    legId,
    outcome: normalizeOutcome(env.OUTCOME),
    ...(failureClass ? { failureClass } : {}),
    traceId,
    spanId,
    runId: safeRunId,
    runAttempt: safeRunAttempt,
    durationMs: Math.round(totalDurationMs),
    ...(totalTurns !== null ? { turns: totalTurns } : {}),
    models: [...modelSet].slice(0, 8),
    usage,
    costUsd: Number(totalCostUsd.toFixed(6)),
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
  mkdirSync(dirname(outFile), { recursive: true });
  writeFileSync(outFile, `${JSON.stringify(record)}\n`, "utf8");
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
