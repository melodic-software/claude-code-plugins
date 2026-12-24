#!/usr/bin/env node
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, isAbsolute, join } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

const LEGS = { key: "api-key", subscription: "subscription", fallback: "fallback" };
const AUTH_FAILED_STATUS = 401;
const STOP_CLASSES = ["credit-stop", "auth", "rate-limit", "overloaded"];
const LIMIT_MASKED_CLASSES = new Set(["timeout", "other"]);
const CREDIT_STOP_STATUSES = new Set([400, 402, 429]);
const CREDIT_STOP_ERRORS = new Set(["billing_error", "rate_limit", "invalid_request"]);
const CREDIT_STOP_PHRASES = [
  /credit balance is too low/iu,
  /you have reached your specified (?:workspace )?api usage limits/iu,
  /you have reached your api usage limits/iu,
  /enforced_spend_limit_reached/u,
];
const REGAIN_ACCESS = /regain access on (\d{4}-\d{2}-\d{2}) at (\d{2}):(\d{2}) UTC/u;
const ERROR_TYPE_ALLOWLIST = [
  ["authentication_error", "auth"],
  ["billing_error", "auth"],
  ["permission_error", "auth"],
  ["rate_limit_error", "rate-limit"],
  ["overloaded_error", "overloaded"],
  ["timeout_error", "overloaded"],
  ["api_error", "overloaded"],
];

const isTrue = (value) => typeof value === "boolean" && value;
const isFalse = (value) => typeof value === "boolean" && !value;
const isNonNegInt = (value) =>
  typeof value === "number" && Number.isSafeInteger(value) && value >= 0;
export const USAGE_KEYS = [
  ["input", ["input", "input_tokens", "inputTokens"]],
  ["output", ["output", "output_tokens", "outputTokens"]],
  [
    "cacheRead",
    ["cacheRead", "cache_read_input_tokens", "cacheReadInputTokens", "cacheReadTokens"],
  ],
  [
    "cacheCreation",
    [
      "cacheCreation",
      "cache_creation_input_tokens",
      "cacheCreationInputTokens",
      "cacheCreationTokens",
    ],
  ],
];
const RESULT_USAGE_FIELDS = [
  ["input", "input_tokens"],
  ["output", "output_tokens"],
  ["cacheRead", "cache_read_input_tokens"],
  ["cacheCreation", "cache_creation_input_tokens"],
];
const toStringLikeJq = (value) => (typeof value === "string" ? value : JSON.stringify(value));
const isoSeconds = (date) =>
  Number.isNaN(date.getTime()) ? null : date.toISOString().replace(/\.000Z$/u, "Z");
const isoFromEpoch = (value) =>
  typeof value === "number" && Number.isFinite(value) && value > 0
    ? isoSeconds(new Date(value < 1e12 ? value * 1000 : value))
    : null;

export function linesToMessages(text) {
  const messages = [];
  for (const line of String(text ?? "").split("\n")) {
    if (line.trim() === "") continue;
    try {
      messages.push(JSON.parse(line));
    } catch {}
  }
  return messages;
}

function cliOnlyRun(messages) {
  const result = messages.findLast((m) => m?.type === "result");
  if (!isTrue(result?.is_error)) return null;
  const assistants = messages.filter((m) => m?.type === "assistant");
  const content = assistants.flatMap((m) =>
    Array.isArray(m.message?.content) ? m.message.content : [],
  );
  if (content.some((block) => block?.type === "tool_use")) return null;
  if (assistants.some((m) => typeof m.error !== "string")) return null;
  const outputTokens = result.usage?.output_tokens;
  if (outputTokens !== undefined && outputTokens !== 0) return null;
  return { result, assistants, content };
}

function creditStopText(messages) {
  const run = cliOnlyRun(messages);
  if (run === null) return null;
  const { result, assistants } = run;
  const status = result.api_error_status;
  if (status === 403 || assistants.some((m) => m.api_error_status === 403)) return null;
  const statusMatches = typeof status === "number" && CREDIT_STOP_STATUSES.has(status);
  const errorMatches = assistants.some((m) => CREDIT_STOP_ERRORS.has(m.error));
  if (!statusMatches && !errorMatches) return null;
  const text = [
    typeof result.result === "string" ? result.result : "",
    ...(Array.isArray(result.errors) ? result.errors : []).map(toStringLikeJq),
    ...run.content.filter((b) => b?.type === "text").map((b) => String(b.text ?? "")),
  ].join("\n");
  return CREDIT_STOP_PHRASES.some((phrase) => phrase.test(text)) ? text : null;
}

export function isCreditStop(messages, { exitCode = null } = {}) {
  if (!Array.isArray(messages) || exitCode === 0) return false;
  return creditStopText(messages) !== null;
}

function creditStopResetsAt(messages) {
  const text = Array.isArray(messages) ? creditStopText(messages) : null;
  const match = text === null ? null : REGAIN_ACCESS.exec(text);
  return match ? isoSeconds(new Date(`${match[1]}T${match[2]}:${match[3]}:00Z`)) : null;
}

function limitStopResetsAt(messages) {
  for (let i = messages.length - 1; i >= 0; i -= 1) {
    const info = messages[i]?.type === "rate_limit_event" && messages[i].rate_limit_info;
    if (!info || typeof info !== "object" || info.status !== "rejected") continue;
    const resetsAt = isoFromEpoch(info.resetsAt ?? info.resets_at);
    if (resetsAt !== null) return resetsAt;
  }
  return null;
}

function rejectionInForce(messages) {
  const at = messages.findLastIndex((m) => m?.type === "rate_limit_event");
  return (
    at !== -1 &&
    messages[at].rate_limit_info?.status === "rejected" &&
    !messages.slice(at + 1).some((m) => m?.type === "assistant" || m?.type === "user")
  );
}

function classFromStatus(status) {
  if (status === 401 || status === 402 || status === 403) return "auth";
  if (status === 429) return "rate-limit";
  if (status >= 500 && status < 600) return "overloaded";
  return "other";
}

function classifyFailure(
  messages,
  { timedOut = false, maxTurns = "", detectCreditStop = false, exitCode = null },
) {
  const last = messages.at(-1);
  if (last === undefined || last === null) return timedOut ? "timeout" : "other";
  if (timedOut) return "timeout";
  if (detectCreditStop && isCreditStop(messages, { exitCode })) return "credit-stop";
  if (typeof last.api_error_status === "number") return classFromStatus(last.api_error_status);
  if (
    last.subtype === "error_max_turns" ||
    (last.subtype === "success" &&
      /^\d{1,6}$/u.test(maxTurns) &&
      Number.isInteger(last.num_turns) &&
      last.num_turns > Number(maxTurns))
  ) {
    return "max-turns";
  }
  const text = (Array.isArray(last.errors) ? last.errors : []).map(toStringLikeJq).join("\n");
  for (const [errorType, failureClass] of ERROR_TYPE_ALLOWLIST) {
    if (text.includes(`"type":"${errorType}"`)) return failureClass;
  }
  return "other";
}

export function judgeLeg({
  leg,
  executionFile,
  exitCode = null,
  timedOut = false,
  maxTurns = "",
  limitResets = null,
}) {
  const parsed = executionFile && existsSync(executionFile) ? readJson(executionFile) : null;
  const messages = Array.isArray(parsed) ? parsed : [];
  if (limitResets !== null) return { failureClass: "rate-limit", resets: limitResets, messages };
  const result = messages.findLast((m) => m?.type === "result");
  if (!timedOut && exitCode === 0 && result && isFalse(result.is_error)) {
    return { failureClass: "", resets: null, messages };
  }
  let failureClass =
    executionFile && existsSync(executionFile)
      ? classifyFailure(messages, {
          timedOut,
          maxTurns,
          detectCreditStop: leg.leg === "api-key",
          exitCode,
        })
      : timedOut
        ? "timeout"
        : "no-execution";
  if (failureClass === "credit-stop") {
    return { failureClass, resets: creditStopResetsAt(messages), messages };
  }
  const resetsAt = limitStopResetsAt(messages);
  if (
    leg.leg !== "api-key" &&
    resetsAt !== null &&
    LIMIT_MASKED_CLASSES.has(failureClass) &&
    rejectionInForce(messages)
  ) {
    failureClass = "rate-limit";
  }
  return { failureClass, resets: failureClass === "rate-limit" ? resetsAt : null, messages };
}

export function handoffReason(
  leg,
  failureClass,
  errorStatus,
  { fallbackReady = false, limitStop = false, creditStop = false } = {},
) {
  const refused = failureClass === "auth" && (errorStatus === 401 || errorStatus === 402);
  if (leg.leg === "api-key") {
    if (failureClass === "credit-stop") return "credit-stop";
    return refused ? "auth" : "";
  }
  if (leg.leg !== "subscription" || !fallbackReady || failureClass === "") return "";
  if (creditStop) return "credit-stop";
  if (refused) return "auth";
  return failureClass === "rate-limit" && limitStop ? "limit-stop" : "";
}

export const LOCAL_CLASSIFIER = { linesToMessages, judgeLeg, isCreditStop, handoffReason };

export const collectRuns = (result) =>
  (Array.isArray(result?.cases) ? result.cases : [])
    .flatMap((kase) => Object.values(kase?.arms ?? {}))
    .flatMap((runs) => (Array.isArray(runs) ? runs : []));

export function erroredTraces(result, base) {
  const traces = [];
  for (const run of collectRuns(result)) {
    if (run?.error === null || run?.error === undefined) continue;
    const path = run.tracePath;
    if (typeof path === "string" && path !== "")
      traces.push(isAbsolute(path) ? path : join(base, path));
  }
  return traces;
}

function readUsageObject(source) {
  if (!source || typeof source !== "object" || Array.isArray(source)) return null;
  const out = {};
  let found = false;
  for (const [canonical, aliases] of USAGE_KEYS) {
    for (const alias of aliases) {
      if (!Object.hasOwn(source, alias)) continue;
      if (isNonNegInt(source[alias])) {
        out[canonical] = source[alias];
        found = true;
      }
      break;
    }
  }
  return found ? out : null;
}

function mergeUsage(target, source) {
  if (!source) return false;
  let merged = false;
  for (const [key] of USAGE_KEYS) {
    if (!isNonNegInt(source[key])) continue;
    target[key] = (target[key] ?? 0) + source[key];
    merged = true;
  }
  return merged;
}

function addModelUsage(target, modelUsage) {
  if (!modelUsage || typeof modelUsage !== "object" || Array.isArray(modelUsage)) return false;
  let sawModel = false;
  for (const entry of Object.values(modelUsage)) {
    if (mergeUsage(target, readUsageObject(entry))) sawModel = true;
  }
  return sawModel;
}

export function extractMessagesUsage(messages) {
  if (!Array.isArray(messages)) return null;
  const total = {};
  const lastResult = messages.findLast((m) => m?.type === "result");
  if (addModelUsage(total, lastResult?.modelUsage)) return total;
  if (mergeUsage(total, readUsageObject(lastResult?.usage))) return total;
  let sawAssistant = false;
  for (const m of messages) {
    if (m?.type === "assistant" && mergeUsage(total, readUsageObject(m.message?.usage))) {
      sawAssistant = true;
    }
  }
  return sawAssistant ? total : null;
}

function resolveTracePath(raw, base) {
  if (typeof raw !== "string" || raw.trim() === "") return "";
  const trimmed = raw.trim();
  return isAbsolute(trimmed) ? trimmed : join(base, trimmed);
}

function addTraceFileUsage(target, tracePath, seenTraces) {
  if (!tracePath || seenTraces.has(tracePath) || !existsSync(tracePath)) return false;
  seenTraces.add(tracePath);
  try {
    return mergeUsage(
      target,
      extractMessagesUsage(linesToMessages(readFileSync(tracePath, "utf8"))),
    );
  } catch {
    return false;
  }
}

function addRunUsage(target, run, base, seenTraces) {
  if (!mergeUsage(target, readUsageObject(run?.usage))) {
    addTraceFileUsage(target, resolveTracePath(run?.tracePath, base), seenTraces);
  }
}

export function collectResultUsage(result, base, seenTraces = new Set()) {
  const total = {};
  if (mergeUsage(total, readUsageObject(result?.usage))) return total;
  for (const run of collectRuns(result)) addRunUsage(total, run, base, seenTraces);
  return Object.keys(total).length > 0 ? total : null;
}

export function toResultUsage(usage) {
  if (!usage) return null;
  const out = {};
  for (const [canonical, wire] of RESULT_USAGE_FIELDS) {
    if (isNonNegInt(usage[canonical])) out[wire] = usage[canonical];
  }
  return Object.keys(out).length > 0 ? out : null;
}

export function judgeStream(text, exitCode, { leg, fallbackReady }, classifier = LOCAL_CLASSIFIER) {
  const dir = mkdtempSync(join(tmpdir(), "eval-handoff-"));
  try {
    const executionFile = join(dir, "execution.json");
    writeFileSync(executionFile, JSON.stringify(classifier.linesToMessages(text)));
    const judged = classifier.judgeLeg({
      leg: { leg },
      executionFile,
      exitCode,
      timedOut: false,
      maxTurns: "",
    });
    const status = judged.messages.at(-1)?.api_error_status;
    const reason = classifier.handoffReason(
      { leg },
      judged.failureClass,
      Number.isInteger(status) ? status : null,
      {
        fallbackReady,
        limitStop: judged.failureClass === "rate-limit" && judged.resets !== null,
        creditStop:
          leg === "subscription" && classifier.isCreditStop(judged.messages, { exitCode }),
      },
    );
    return { failureClass: judged.failureClass, reason };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

export function judgeLegStreams(streams, options, classifier = LOCAL_CLASSIFIER) {
  let laneClass = "";
  for (const { text, exitCode } of streams) {
    const { failureClass, reason } = judgeStream(text, exitCode, options, classifier);
    if (reason !== "") return { handoff: true, reason, laneClass: failureClass };
    if (laneClass === "" && STOP_CLASSES.includes(failureClass)) laneClass = failureClass;
  }
  return { handoff: false, reason: "", laneClass };
}

function authFailed(result) {
  return isTrue(result?.partial) && result.partialReason === "auth_failed";
}

export function withPartials(
  verdict,
  results,
  { leg, fallbackReady },
  classifier = LOCAL_CLASSIFIER,
) {
  if (verdict.handoff || !results.some(authFailed)) return verdict;
  const reason = classifier.handoffReason({ leg }, "auth", AUTH_FAILED_STATUS, { fallbackReady });
  return { handoff: reason !== "", reason, laneClass: "auth" };
}

export function readJson(path) {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch {
    return null;
  }
}

function collectProbeStream(env, streams, legUsage) {
  if (!env.PROBE || !existsSync(env.PROBE)) return;
  const exitCode = Number.parseInt(env.PROBE_EXIT ?? "", 10);
  const probeText = readFileSync(env.PROBE, "utf8");
  streams.push({ text: probeText, exitCode: Number.isInteger(exitCode) ? exitCode : 1 });
  mergeUsage(legUsage, extractMessagesUsage(linesToMessages(probeText)));
}

function collectResultStreams(resultFiles, streams, legUsage, seenTraces) {
  let seconds = null;
  let cost = null;
  const results = [];
  const add = (sum, value) => (typeof value === "number" && value >= 0 ? (sum ?? 0) + value : sum);
  for (const file of resultFiles) {
    const result = readJson(file);
    results.push(result);
    seconds = add(seconds, result?.durationSeconds);
    cost = add(cost, result?.costUsd);
    mergeUsage(legUsage, collectResultUsage(result, dirname(file), seenTraces));
    for (const trace of erroredTraces(result, dirname(file))) {
      if (existsSync(trace)) streams.push({ text: readFileSync(trace, "utf8"), exitCode: 1 });
    }
  }
  return { results, seconds, cost };
}

function writeLegResultFile(path, verdict, { seconds, cost, legUsage }) {
  if (!path) return;
  const resultUsage = toResultUsage(legUsage);
  const message = {
    type: "result",
    subtype: verdict.laneClass === "" ? "success" : "error_during_execution",
    is_error: verdict.laneClass !== "",
    ...(seconds === null ? {} : { duration_ms: Math.round(seconds * 1000) }),
    ...(cost === null ? {} : { total_cost_usd: cost }),
    ...(resultUsage === null ? {} : { usage: resultUsage }),
  };
  writeFileSync(path, `${JSON.stringify([message])}\n`);
}

function main(env) {
  const leg = LEGS[env.LEG];
  if (!leg)
    throw new Error(`LEG must be key, subscription or fallback, not ${JSON.stringify(env.LEG)}`);
  const streams = [];
  const legUsage = {};
  const seenTraces = new Set();
  collectProbeStream(env, streams, legUsage);
  const resultFiles = (env.RESULTS ?? "").split("\n").filter(Boolean);
  const { results, seconds, cost } = collectResultStreams(
    resultFiles,
    streams,
    legUsage,
    seenTraces,
  );
  const options = { leg, fallbackReady: env.FALLBACK_READY === "true" };
  const verdict = withPartials(
    judgeLegStreams(streams, options, LOCAL_CLASSIFIER),
    results,
    options,
    LOCAL_CLASSIFIER,
  );
  writeLegResultFile(env.LEG_RESULT, verdict, { seconds, cost, legUsage });
  return [
    `handoff=${verdict.handoff}`,
    `handoff-reason=${verdict.reason}`,
    `lane-class=${verdict.laneClass}`,
    `outcome=${verdict.laneClass === "" ? "success" : "failure"}`,
  ].join("\n");
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  try {
    console.log(main(process.env));
  } catch (error) {
    console.error(`eval-handoff: ${error.message}`);
    process.exit(2);
  }
}
