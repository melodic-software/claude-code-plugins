const CLOSED_TOKEN_PATTERN = /^[a-z0-9][a-z0-9_:-]{0,63}$/iu;

const ERROR_TYPE_ALLOWLIST = Object.freeze([
  ["authentication_error", "auth"],
  ["billing_error", "auth"],
  ["permission_error", "auth"],
  ["rate_limit_error", "rate-limit"],
  ["overloaded_error", "overloaded"],
  ["timeout_error", "overloaded"],
  ["api_error", "overloaded"],
]);

export const USAGE_KEYS = Object.freeze([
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
]);

const CREDIT_STOP_STATUSES = new Set([400, 402, 429]);
const CREDIT_STOP_ERRORS = new Set(["billing_error", "rate_limit", "invalid_request"]);
const CREDIT_STOP_PHRASES = [
  /credit balance is too low/iu,
  /you have reached your specified (?:workspace )?api usage limits/iu,
  /you have reached your api usage limits/iu,
  /enforced_spend_limit_reached/u,
];
const REGAIN_ACCESS = /regain access on (\d{4}-\d{2}-\d{2}) at (\d{2}):(\d{2}) UTC/u;

const isTrue = (value) => typeof value === "boolean" && value;
const toStringLikeJq = (value) => (typeof value === "string" ? value : JSON.stringify(value));
const isoSeconds = (date) =>
  Number.isNaN(date.getTime()) ? null : date.toISOString().replace(/\.000Z$/u, "Z");

export function sanitizeClosedToken(raw) {
  if (typeof raw !== "string") return "";
  const trimmed = raw.trim();
  return CLOSED_TOKEN_PATTERN.test(trimmed) ? trimmed : "";
}

export function parseJsonLines(text, { objectsOnly = true } = {}) {
  const entries = [];
  for (const rawLine of String(text ?? "").split("\n")) {
    const trimmed = rawLine.trim();
    if (!trimmed) continue;
    try {
      const parsed = JSON.parse(trimmed);
      if (!objectsOnly || (parsed !== null && typeof parsed === "object")) {
        entries.push(parsed);
      }
    } catch {}
  }
  return entries;
}

export function parseExecutionMessages(text, { objectsOnly = true } = {}) {
  const trimmed = String(text ?? "").trim();
  if (!trimmed) return [];
  try {
    const parsed = JSON.parse(trimmed);
    if (Array.isArray(parsed)) {
      return objectsOnly
        ? parsed.filter((entry) => entry !== null && typeof entry === "object")
        : parsed;
    }
    if (parsed !== null && typeof parsed === "object") return [parsed];
  } catch {}
  return parseJsonLines(trimmed, { objectsOnly });
}

function selectStopReason(lastResult, lastAssistant) {
  const subtype =
    typeof lastResult?.subtype === "string" && lastResult.subtype !== "success"
      ? lastResult.subtype
      : "";
  for (const candidate of [lastResult?.stop_reason, lastAssistant?.message?.stop_reason, subtype]) {
    const clean = sanitizeClosedToken(candidate);
    if (clean) return clean;
  }
  return "";
}

export function extractStopReason(messages) {
  if (!Array.isArray(messages)) return "";
  const lastResult = messages.findLast((msg) => msg?.type === "result") ?? null;
  const lastAssistant = messages.findLast((msg) => msg?.type === "assistant") ?? null;
  return selectStopReason(lastResult, lastAssistant);
}

export function extractModels(messages, { order = "usage-first", sortModelUsage = false } = {}) {
  if (!Array.isArray(messages)) return [];
  const lastResult = messages.findLast((msg) => msg?.type === "result") ?? null;
  const modelUsage = lastResult?.modelUsage;
  const rawUsed =
    modelUsage && typeof modelUsage === "object" && !Array.isArray(modelUsage)
      ? Object.keys(modelUsage)
      : [];
  const used = (sortModelUsage ? rawUsed.toSorted((a, b) => a.localeCompare(b)) : rawUsed)
    .map((name) => name.trim())
    .filter(Boolean);
  const inits = messages
    .filter(
      (msg) => msg?.type === "system" && msg.subtype === "init" && typeof msg.model === "string",
    )
    .map((msg) => msg.model.trim())
    .filter(Boolean);
  return order === "init-first" ? [...inits, ...used] : [...used, ...inits];
}

function parseUsageCount(value, { round = false } = {}) {
  if (typeof value !== "number" || !Number.isFinite(value) || value < 0) return null;
  const count = round ? Math.round(value) : value;
  return Number.isSafeInteger(count) ? count : null;
}

export function readUsageObject(source, { round = false } = {}) {
  if (!source || typeof source !== "object" || Array.isArray(source)) return null;
  const out = {};
  let found = false;
  for (const [canonical, aliases] of USAGE_KEYS) {
    let raw;
    for (const alias of aliases) {
      if (!Object.hasOwn(source, alias)) continue;
      if (source[alias] === undefined || source[alias] === null) continue;
      raw = source[alias];
      break;
    }
    const count = parseUsageCount(raw, { round });
    if (count !== null) {
      out[canonical] = count;
      found = true;
    }
  }
  return found ? out : null;
}

export function mergeUsage(target, source, { round = false } = {}) {
  const normalized = readUsageObject(source, { round });
  if (!normalized) return false;
  let merged = false;
  for (const [key] of USAGE_KEYS) {
    if (!Object.hasOwn(normalized, key)) continue;
    target[key] = (target[key] ?? 0) + normalized[key];
    merged = true;
  }
  return merged;
}

function addModelUsage(target, modelUsage, options) {
  if (!modelUsage || typeof modelUsage !== "object" || Array.isArray(modelUsage)) return false;
  let sawModel = false;
  for (const entry of Object.values(modelUsage)) {
    if (mergeUsage(target, entry, options)) sawModel = true;
  }
  return sawModel;
}

export function extractMessagesUsage(messages, { round = false } = {}) {
  if (!Array.isArray(messages)) return null;
  const options = { round };
  const total = {};
  const lastResult = messages.findLast((msg) => msg?.type === "result");
  if (addModelUsage(total, lastResult?.modelUsage, options)) return total;
  if (mergeUsage(total, lastResult?.usage, options)) return total;
  let sawAssistant = false;
  for (const msg of messages) {
    if (msg?.type === "assistant" && mergeUsage(total, msg.message?.usage, options)) {
      sawAssistant = true;
    }
  }
  return sawAssistant ? total : null;
}

function cliOnlyRun(messages) {
  const result = messages.findLast((msg) => msg?.type === "result");
  if (!isTrue(result?.is_error)) return null;
  const assistants = messages.filter((msg) => msg?.type === "assistant");
  const content = assistants.flatMap((msg) =>
    Array.isArray(msg.message?.content) ? msg.message.content : [],
  );
  if (content.some((block) => block?.type === "tool_use")) return null;
  if (assistants.some((msg) => typeof msg.error !== "string")) return null;
  const outputTokens = result.usage?.output_tokens;
  if (outputTokens !== undefined && outputTokens !== 0) return null;
  return { result, assistants, content };
}

function creditStopText(messages) {
  const run = cliOnlyRun(messages);
  if (run === null) return null;
  const { result, assistants } = run;
  const status = result.api_error_status;
  if (status === 403 || assistants.some((msg) => msg.api_error_status === 403)) return null;
  const statusMatches = typeof status === "number" && CREDIT_STOP_STATUSES.has(status);
  const errorMatches = assistants.some((msg) => CREDIT_STOP_ERRORS.has(msg.error));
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

export function creditStopResetsAt(messages) {
  const text = Array.isArray(messages) ? creditStopText(messages) : null;
  const match = text === null ? null : REGAIN_ACCESS.exec(text);
  return match ? isoSeconds(new Date(`${match[1]}T${match[2]}:${match[3]}:00Z`)) : null;
}

function classFromStatus(status) {
  if (status === 401 || status === 402 || status === 403) return "auth";
  if (status === 429) return "rate-limit";
  if (status >= 500 && status < 600) return "overloaded";
  return "other";
}

function isMaxTurnsExceeded(last, maxTurns) {
  if (last.subtype === "error_max_turns") return true;
  const limit = String(maxTurns ?? "").trim();
  if (last.subtype !== "success" || !/^\d{1,6}$/u.test(limit)) return false;
  return Number.isInteger(last.num_turns) && last.num_turns > Number(limit);
}

function matchErrorType(last) {
  const text = (Array.isArray(last.errors) ? last.errors : []).map(toStringLikeJq).join("\n");
  for (const [errorType, failureClass] of ERROR_TYPE_ALLOWLIST) {
    if (text.includes(`"type":"${errorType}"`)) return failureClass;
  }
  return "other";
}

export function classifyFailure(
  messages,
  {
    exists = true,
    timedOut = false,
    maxTurns = "",
    detectCreditStop = false,
    exitCode = null,
  } = {},
) {
  if (!exists) return timedOut ? "timeout" : "no-execution";
  if (timedOut) return "timeout";
  const last = Array.isArray(messages) ? messages.at(-1) : undefined;
  if (!last || typeof last !== "object") return "other";
  if (detectCreditStop && isCreditStop(messages, { exitCode })) return "credit-stop";
  if (typeof last.api_error_status === "number") return classFromStatus(last.api_error_status);
  if (isMaxTurnsExceeded(last, maxTurns)) return "max-turns";
  return matchErrorType(last);
}
