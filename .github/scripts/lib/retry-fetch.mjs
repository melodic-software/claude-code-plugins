import { appendFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";

import { limitWaitMs, SIGNALS } from "../../actions/log-api-budget/rate-guard.mjs";

const RETRY_CAPS_MS = [4000, 8000];
const RATE_WAIT_BUDGET_MS = 60_000;

async function rateLimitWait(url, response, now) {
  if (!SIGNALS.statuses.includes(response?.status)) return null;
  let body = null;
  try {
    body = typeof response.clone === "function" ? await response.clone().text() : null;
  } catch {
  }
  return limitWaitMs({ url, status: response.status, headers: response.headers, body }, { now: now(), secondaryOn429: true });
}

export const networkError = (error) =>
  error?.name === "TimeoutError" ||
  error?.name === "AbortError" ||
  (error?.name === "TypeError" && error.message === "fetch failed") ||
  typeof error?.cause?.code === "string";

export function isGraphQLRead(url, init = {}) {
  if (init.method !== "POST" || !/\/graphql$/.test(String(url)) || typeof init.body !== "string") {
    return false;
  }
  try {
    const query = JSON.parse(init.body)?.query;
    const text = typeof query === "string" ? query.replace(/#[^\n]*/g, "").trim() : "";
    return /^(query\b|\{)/.test(text) && !/\b(mutation|subscription)\b/.test(query);
  } catch {
    return false;
  }
}

const TAG_REF_PATH = /^(\/api\/v3)?\/repos\/[^/]+\/[^/]+\/git\/ref\/tags\/./;

export function recordFailure({ method, url, status, dir = process.env.RUNNER_TEMP }) {
  if (!dir) return;
  try {
    const path = new URL(String(url?.url ?? url), "https://api.github.com").pathname;
    const verb = String(method ?? "GET").toUpperCase();
    if (verb === "GET" && status === 404 && TAG_REF_PATH.test(path)) return;
    mkdirSync(join(dir, "lane-run-report"), { recursive: true });
    appendFileSync(join(dir, "lane-run-report", "api-failures.jsonl"), `${JSON.stringify({ method: String(method ?? "GET").toUpperCase(), path, status })}\n`);
  } catch {
  }
}

const label = (error) =>
  [error?.name ?? "Error", typeof error?.cause?.code === "string" ? error.cause.code : null].filter(Boolean).join(" ");

async function attemptFetch(fetchImpl, url, init) {
  try {
    return { response: await fetchImpl(url, init), error: undefined };
  } catch (thrown) {
    return { response: undefined, error: thrown };
  }
}

function finalizeAttempt({ error, response, method, url, counted, failureDir }) {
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

function formatRetryWarning(error, response, limited) {
  if (error !== undefined) return `failed (${label(error)})`;
  return `answered ${response.status}${limited ? " on a rate limit" : ""}`;
}

async function resolveRetryLimit({ error, resend, counted, cap, url, response, now, rateWaited }) {
  if (error !== undefined || !resend || counted || cap === undefined) return { limit: null, limited: false };
  const limit = await rateLimitWait(url, response, now);
  return { limit, limited: limit !== null && rateWaited + limit <= RATE_WAIT_BUDGET_MS };
}

async function runRetryFetch({ url, init, safeToResend, fetchImpl, sleep, random, log, now, failureDir, counted, state }) {
  const method = init.method ?? "GET";
  const resend = method === "GET" || safeToResend || isGraphQLRead(url, init);
  for (let attempt = 0; ; attempt += 1) {
    const { response, error } = await attemptFetch(fetchImpl, url, init);
    const cap = RETRY_CAPS_MS[attempt];
    const { limit, limited } = await resolveRetryLimit({ error, resend, counted, cap, url, response, now, rateWaited: state.rateWaited });
    const failed = error !== undefined ? networkError(error) : response.status >= 500 || limited;
    if (!failed || !resend || cap === undefined) {
      return finalizeAttempt({ error, response, method, url, counted, failureDir });
    }
    await response?.body?.cancel().catch(() => {});
    const wait = limited ? limit : Math.round(random() * cap);
    if (limited) state.rateWaited += limit;
    log(`::warning::${method} ${url} ${formatRetryWarning(error, response, limited)}; sending it again in ${wait} ms (retry ${attempt + 1} of ${RETRY_CAPS_MS.length})`);
    await sleep(wait);
  }
}

export function retryFetch(fetchImpl, options = {}) {
  const {
    sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
    random = Math.random,
    log = (line) => console.log(line),
    now = Date.now,
    failureDir,
  } = options;
  const state = { rateWaited: 0 };
  const counted = Boolean(fetchImpl?.[Symbol.for("api-budget.counted")]);
  return function send(url, { safeToResend = false, ...init } = {}) {
    return runRetryFetch({ url, init, safeToResend, fetchImpl, sleep, random, log, now, failureDir, counted, state });
  };
}

export function retryApi({ fetch, apiUrl, token, sleep }) {
  const send = retryFetch(fetch, { sleep });
  return async (method, path, body, { safeToResend = false, accept } = {}) => {
    const response = await send(`${apiUrl}${path}`, {
      method,
      safeToResend,
      headers: {
        Accept: accept ?? "application/vnd.github+json",
        Authorization: `Bearer ${token}`,
        "X-GitHub-Api-Version": "2022-11-28",
      },
      ...(body === undefined ? {} : { body: JSON.stringify(body) }),
    });
    if (!response.ok) {
      throw Object.assign(new Error(`${method} ${path} answered ${response.status}`), { status: response.status });
    }
    if (accept !== undefined) return response.text();
    return response.status === 204 ? null : response.json();
  };
}
