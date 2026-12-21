import process from "node:process";

import { limitWaitMs, recordFailure, refusedForLimit, RESEND, SIGNALS } from "../../actions/log-api-budget/rate-guard.mjs";

const defaultSleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export const RESEND_ONCE = Symbol("resend a write once");
const WRITE_RETRY_DELAY_MS = 3000;
export const ATTEMPT_TIMEOUT_MS = 20_000;
const DEFAULT_RATE_WAIT_BUDGET_MS = 60_000;

export const networkFailure = (error) =>
  error?.name === "TimeoutError" ||
  error?.name === "AbortError" ||
  (error?.name === "TypeError" && error.message === "fetch failed") ||
  typeof error?.cause?.code === "string";

/** An error's name and cause code, never its message: undici puts a whole header value, the token included, in some messages. */
export const errorLabel = (error) =>
  [error?.name ?? "Error", typeof error?.cause?.code === "string" ? error.cause.code : null].filter(Boolean).join(" ");

/**
 * A GraphQL read: a POST to /graphql whose document starts with `query` or
 * `{` past any `#` comments, holds no `mutation` or `subscription` word
 * anywhere in the raw text, and whose request names no operationName.
 */
export function isGraphQLRead(url, init = {}) {
  if (String(init?.method ?? "").toUpperCase() !== "POST" || !String(url).endsWith("/graphql") || typeof init.body !== "string") {
    return false;
  }
  try {
    const request = JSON.parse(init.body);
    const query = request?.query;
    return (
      typeof query === "string" &&
      request.operationName === undefined &&
      /^(query\b|\{)/.test(query.replace(/#[^\n]*/g, "").trim()) &&
      !/\b(mutation|subscription)\b/.test(query)
    );
  } catch {
    return false;
  }
}

export async function brokenBody(response) {
  if (response.status !== 200) {
    return false;
  }
  const text = await response.clone().text();
  if (text === "") {
    return true;
  }
  if (!/json/i.test(response.headers.get("content-type") ?? "")) {
    return false;
  }
  try {
    JSON.parse(text);
    return false;
  } catch {
    return true;
  }
}

async function rateLimitWait(url, response, now) {
  if (!SIGNALS.statuses.includes(response?.status)) return null;
  let body = null;
  try {
    body = typeof response.clone === "function" ? await response.clone().text() : null;
  } catch {}
  return limitWaitMs({ url, status: response.status, headers: response.headers, body }, { now: now(), secondaryOn429: true });
}

function buildAttemptSignal(initSignal, idempotent, attemptTimeoutMs) {
  if (!idempotent || attemptTimeoutMs === null || attemptTimeoutMs === undefined) return initSignal;
  const timeout = AbortSignal.timeout(attemptTimeoutMs);
  return initSignal ? AbortSignal.any([initSignal, timeout]) : timeout;
}

function buildAttemptInit({ init, signal, latch, latchResend }) {
  if (signal === init.signal && latch === null) return init;
  return {
    ...init,
    ...(signal === init.signal ? {} : { signal }),
    ...(latch === null ? {} : { [RESEND]: latchResend }),
  };
}

async function runSingleAttempt({ fetchImpl, url, init, checkBroken }) {
  try {
    const response = await fetchImpl(url, init);
    const broken = checkBroken && (await brokenBody(response));
    return { response, error: undefined, broken };
  } catch (thrown) {
    return { response: undefined, error: thrown, broken: false };
  }
}

function isRetryableFailure({ error, response, broken, limited, signal }) {
  if (error !== undefined) return networkFailure(error) && !signal?.aborted;
  return response.status >= 500 || broken || limited;
}

function retryFailureReason({ error, response, broken, limited }) {
  if (error !== undefined) return `failed (${errorLabel(error)})`;
  if (broken) return `answered ${response.status} with an empty or unparsable body`;
  return `answered ${response.status}${limited ? " on a rate limit" : ""}`;
}

async function waitWriteResendOnce({ method, url, error, response, delayMs, log, sleep }) {
  await response?.body?.cancel().catch(() => {});
  const what = error !== undefined ? `failed (${errorLabel(error)})` : `answered ${response.status}`;
  log(`::warning::${method} ${url} ${what}; sending it again in ${delayMs} ms (it is safe to send twice; retry 1 of 1)`);
  await sleep(delayMs);
}

function finalizeAttempt({ error, response, method, url, counted, recordFinalFailure, failureDir }) {
  if (recordFinalFailure) {
    const dir = failureDir ?? process.env.RUNNER_TEMP;
    if (error !== undefined) {
      recordFailure({ method, url, status: 0, dir });
      throw error;
    }
    if (response.status >= 400 && !counted) {
      recordFailure({ method, url, status: response.status, dir });
    }
    return response;
  }
  if (error !== undefined) throw error;
  return response;
}

async function resolveRateLimitOutcome({ error, response, url, latch, latchResend, resendable, counted, delay, now, state, rateWaitBudgetMs }) {
  if (error !== undefined) return { limited: false, inlineRateWait: null };
  if (latch !== null) {
    const limited = latchResend && latch.waits(url) && (await refusedForLimit(response));
    return { limited, inlineRateWait: null };
  }
  if (!resendable || counted || delay === undefined) return { limited: false, inlineRateWait: null };
  const limit = await rateLimitWait(url, response, now);
  const limited = limit !== null && state.rateWaited + limit <= rateWaitBudgetMs;
  return { limited, inlineRateWait: limited ? limit : null };
}

async function evaluateAttempt({ url, init, idempotent, resendable, attempt, policy, state }) {
  const { delaysMs, attemptTimeoutMs, checkBrokenBody, retryBudgetMs, rateWaitBudgetMs, latch, resendLimited, counted, sendImpl, now, random } = policy;
  const delay = delaysMs[attempt];
  const signal = buildAttemptSignal(init.signal, idempotent, attemptTimeoutMs);
  const started = now();
  const latchResend = Boolean(latch && resendLimited && resendable && delay !== undefined && state.spent <= retryBudgetMs);
  const attemptInit = buildAttemptInit({ init, signal, latch, latchResend });
  const { response, error, broken } = await runSingleAttempt({ fetchImpl: sendImpl, url, init: attemptInit, checkBroken: checkBrokenBody && idempotent });
  const { limited, inlineRateWait } = await resolveRateLimitOutcome({
    error,
    response,
    url,
    latch,
    latchResend,
    resendable,
    counted,
    delay,
    now,
    state,
    rateWaitBudgetMs,
  });
  const failed = isRetryableFailure({ error, response, broken, limited, signal: init.signal });
  if (failed && !limited && Number.isFinite(retryBudgetMs)) {
    state.spent += now() - started;
  }
  const wait = delay === undefined ? 0 : limited ? (inlineRateWait ?? 0) : Math.round(random() * delay);
  return { response, error, broken, limited, failed, delay, wait };
}

function isRetryStop({ failed, resendable, delay, spent, wait, retryBudgetMs }) {
  return !failed || !resendable || delay === undefined || spent + wait > retryBudgetMs;
}

function canResendWriteOnce({ outcome, resendable, init, attempt }) {
  return outcome.failed && !resendable && Object.is(init[RESEND_ONCE], true) && attempt === 0;
}

async function waitBeforeRetry({ method, url, attempt, outcome, policy, state }) {
  const { delaysMs, retryBudgetMs, latch, sleep, log } = policy;
  await outcome.response?.body?.cancel().catch(() => {});
  if (latch !== null && outcome.limited) return;
  if (outcome.limited) state.rateWaited += outcome.wait;
  else if (Number.isFinite(retryBudgetMs)) state.spent += outcome.wait;
  log(`::warning::${method} ${url} ${retryFailureReason(outcome)}; sending it again in ${outcome.wait} ms (retry ${attempt + 1} of ${delaysMs.length})`);
  await sleep(outcome.wait);
}

async function runRetryLoop({ url, init, safeToResend, policy, state }) {
  const { writeRetryDelayMs, retryBudgetMs, latch, counted, recordFinalFailure, failureDir, sleep, log } = policy;
  const method = init.method ?? "GET";
  const idempotent = method === "GET" || isGraphQLRead(url, init);
  const resendable = idempotent || safeToResend;
  for (let attempt = 0; ; attempt += 1) {
    if (latch !== null) await latch.waitOut(url, method, sleep);
    const outcome = await evaluateAttempt({ url, init, idempotent, resendable, attempt, policy, state });
    if (canResendWriteOnce({ outcome, resendable, init, attempt })) {
      await waitWriteResendOnce({ method, url, error: outcome.error, response: outcome.response, delayMs: writeRetryDelayMs, log, sleep });
      continue;
    }
    if (isRetryStop({ failed: outcome.failed, resendable, delay: outcome.delay, spent: state.spent, wait: outcome.wait, retryBudgetMs })) {
      return finalizeAttempt({ error: outcome.error, response: outcome.response, method, url, counted, recordFinalFailure, failureDir });
    }
    await waitBeforeRetry({ method, url, attempt, outcome, policy, state });
  }
}

/**
 * Unified HTTP retry core parameterized by policy options.
 * Adapters (`retryServerErrors`, `retryFetch`) configure backoff delays,
 * timeouts, broken-body checks, rate-guard latch integration, budgets,
 * and final failure recording without duplicating retry or classification logic.
 */
export function retryRequest(fetchImpl, options = {}) {
  const {
    delaysMs = [2000, 4000],
    attemptTimeoutMs = null,
    checkBrokenBody = false,
    retryBudgetMs = Number.POSITIVE_INFINITY,
    rateWaitBudgetMs = DEFAULT_RATE_WAIT_BUDGET_MS,
    writeRetryDelayMs = WRITE_RETRY_DELAY_MS,
    latch = null,
    resendLimited = false,
    floorGraceMs = 0,
    recordFinalFailure = false,
    failureDir,
    sleep = defaultSleep,
    random = Math.random,
    log = (line) => console.log(line),
    now = () => Date.now(),
  } = options;
  const sendImpl = latch === null ? fetchImpl : latch.guard(fetchImpl, { sleep, floorGraceMs });
  const counted = Boolean(sendImpl?.[Symbol.for("api-budget.counted")]);
  const state = { spent: 0, rateWaited: 0 };
  const policy = {
    delaysMs,
    attemptTimeoutMs,
    checkBrokenBody,
    retryBudgetMs,
    rateWaitBudgetMs,
    writeRetryDelayMs,
    latch,
    resendLimited,
    counted,
    recordFinalFailure,
    failureDir,
    sendImpl,
    sleep,
    random,
    log,
    now,
  };
  return function send(url, { safeToResend = false, ...init } = {}) {
    return runRetryLoop({ url, init, safeToResend, policy, state });
  };
}
