import { appendFileSync, mkdirSync, readFileSync, writeSync } from "node:fs";
import { dirname, join } from "node:path";
import process from "node:process";

import {
  classify,
  headerReader,
  intHeader,
  MAX_RESET,
  parseBody,
  RESEND,
  refusedForLimit,
  resetLabel,
  SIGNALS,
} from "./rate-limit-classify.mjs";
import {
  API_POOLS,
  apiLimits,
  apiLimitsOrBuiltIn,
  BUILT_IN_LIMITS,
  entryOf,
  FILE_ONLY_FIELDS,
  isContentWrite,
  PLACEHOLDERS,
  poolOf,
  REST_PATH_WORDS,
  readingLine,
  routeOf,
  routeOk,
} from "./rate-limits.mjs";

export {
  API_POOLS,
  apiLimits,
  apiLimitsOrBuiltIn,
  BUILT_IN_LIMITS,
  classify,
  entryOf,
  FILE_ONLY_FIELDS,
  isContentWrite,
  PLACEHOLDERS,
  poolOf,
  RESEND,
  REST_PATH_WORDS,
  readingLine,
  refusedForLimit,
  resetLabel,
  routeOf,
  routeOk,
  SIGNALS,
};

export const WAIT_BUDGET_SECONDS = Object.freeze({
  step: 60,
  ciStatusReads: 765,
  rerunCiStatus: 600,
  rerunCiStatusRate: 720,
  mergeGroup: 600,
  workResolveIssue: 1200,
});

export const SERVER_RETRY_BUDGET_MS = WAIT_BUDGET_SECONDS.step * 1000;

export function waitBudgetMs(value = process.env.API_BUDGET_WAIT_SECONDS) {
  const seconds = /^\d{1,4}$/.test(String(value ?? "")) ? Number(value) : 0;
  return seconds * 1000 > SERVER_RETRY_BUDGET_MS && seconds <= WAIT_BUDGET_SECONDS.workResolveIssue
    ? seconds * 1000
    : SERVER_RETRY_BUDGET_MS;
}

export function recordReading({
  token = process.env.API_BUDGET_TOKEN,
  dir = process.env.RUNNER_TEMP,
  status,
  headers,
  route,
}) {
  if (!dir || !/^[a-z][a-z0-9-]{0,39}$/.test(token ?? "")) {
    return;
  }
  const line = readingLine(status, headers, route);
  try {
    mkdirSync(join(dir, "api-budget"), { recursive: true });
    appendFileSync(join(dir, "api-budget", token), line);
    scriptCalls.count(token, line);
  } catch {}
}

export function recordFailure({ method, url, status, dir = process.env.RUNNER_TEMP }) {
  if (!dir) {
    return;
  }
  try {
    const path = new URL(String(url?.url ?? url), "https://api.github.com").pathname;
    const verb = String(method ?? "GET").toUpperCase();
    if (
      verb === "GET" &&
      status === 404 &&
      /^(\/api\/v3)?\/repos\/[^/]+\/[^/]+\/git\/ref\/tags\/./.test(path)
    ) {
      return;
    }
    mkdirSync(join(dir, "lane-run-report"), { recursive: true });
    appendFileSync(
      join(dir, "lane-run-report", "api-failures.jsonl"),
      `${JSON.stringify({ method: verb, path, status })}\n`,
    );
  } catch {}
}

export function createScriptCalls({ format = process.env.API_BUDGET_FORMAT ?? "plain" } = {}) {
  const tokens = { "github-token": 0, "lanes-app": 0 };
  let notModified = 0;
  let graphql = 0;
  return {
    count(token, line) {
      const fields = line.trim().split(" ");
      if (fields[0] === "304") {
        notModified += 1;
      } else {
        tokens[token] = (tokens[token] ?? 0) + 1;
      }
      graphql += fields[5] === "graphql" ? 1 : 0;
    },
    line(name) {
      if (format === "notice") {
        const allTokens = Object.entries(tokens)
          .map(([token, n]) => `${token}=${n}`)
          .join(" ");
        return `::notice title=api-calls::script=${name} ${allTokens} not-modified=${notModified} graphql=${graphql}\n`;
      }
      const tokenParts = Object.entries(tokens)
        .filter(([, n]) => n > 0)
        .map(([token, n]) => `${token}=${n}`);
      if (tokenParts.length === 0 && notModified === 0 && graphql === 0) {
        return "";
      }
      const parts = [`script=${name}`, ...tokenParts];
      if (notModified > 0) parts.push(`not-modified=${notModified}`);
      if (graphql > 0) parts.push(`graphql=${graphql}`);
      return `api-calls ${parts.join(" ")}\n`;
    },
  };
}
export const scriptCalls = createScriptCalls();
const SCRIPT = process.env.API_BUDGET_SCRIPT ?? "";
if (/^[a-z][a-z0-9-]{0,39}$/.test(SCRIPT)) {
  process.on("exit", () => {
    try {
      const output = scriptCalls.line(SCRIPT);
      if (output) {
        writeSync(1, output);
      }
    } catch {}
  });
}

const bearerOf = (headers) => {
  const value =
    typeof headers?.get === "function"
      ? headers.get("authorization")
      : Object.entries(headers ?? {}).find(([name]) => name.toLowerCase() === "authorization")?.[1];
  return String(value ?? "").replace(/^(bearer|token)\s+/i, "");
};
export function budgetToken(init, { token, env = process.env } = {}) {
  if (token) {
    return token;
  }
  const own = env.GH_TOKEN || env.GITHUB_TOKEN;
  const bearer = bearerOf(init?.headers);
  return env.API_BUDGET_OVERRIDE_TOKEN && own && bearer && bearer !== own
    ? env.API_BUDGET_OVERRIDE_TOKEN
    : env.API_BUDGET_TOKEN;
}

export const COUNTED = Symbol.for("api-budget.counted");
export const countsRequests = (fetchImpl) => Object.assign(fetchImpl, { [COUNTED]: true });
export function countRequests(fetchImpl, { token } = {}) {
  if (fetchImpl?.[COUNTED]) {
    return fetchImpl;
  }
  return countsRequests(async function counted(url, init = {}) {
    const response = await fetchImpl(url, init);
    recordReading({
      token: budgetToken(init, { token }),
      status: response.status,
      headers: response.headers,
      route: routeOf(url),
    });
    if (response.status >= 400) {
      recordFailure({ method: init.method, url, status: response.status });
    }
    return response;
  });
}

export function recordContentWrite({ dir = process.env.RUNNER_TEMP, at }) {
  if (!dir || !Number.isSafeInteger(at)) {
    return;
  }
  try {
    mkdirSync(join(dir, "api-budget"), { recursive: true });
    appendFileSync(join(dir, "api-budget", "content-creation"), `${at}\n`);
  } catch {}
}

export function serverErrorHold({ status, headers, body }) {
  const get = headerReader(headers);
  if (
    !(status >= 500 && status <= 599) ||
    intHeader(get, "retry-after") === null ||
    intHeader(get, "x-ratelimit-remaining") === 0
  ) {
    return false;
  }
  const parsed = parseBody(body);
  const errors = Array.isArray(parsed?.errors) ? parsed.errors : [];
  const texts = [parsed?.message, ...errors.map((error) => error?.message)].map((text) =>
    String(text ?? ""),
  );
  return (
    !texts.some((text) => SIGNALS.message.test(text)) &&
    !errors.some((error) => error?.type === SIGNALS.graphqlErrorType)
  );
}

export function limitWaitMs(answer, { now = Date.now(), secondaryOn429 = false } = {}) {
  const verdict = classify(answer, { now, secondaryOn429 });
  if (!verdict.latched) {
    return null;
  }
  if (verdict.reset_source === "retry-after") {
    return intHeader(headerReader(answer.headers), "retry-after") * 1000;
  }
  return verdict.reset_source === "fallback"
    ? (verdict.reset - Math.floor(now / 1000)) * 1000
    : Math.max(0, verdict.reset * 1000 - now);
}

export function headerStop({ url, status, headers }, options) {
  const verdict = classify({ url, status, headers, body: null }, options);
  return verdict.latched && verdict.reset_source !== "fallback"
    ? { pool: verdict.pool, reset: verdict.reset }
    : null;
}

const poolLabel = (pool) => (pool === "*" ? "API" : `${pool} API`);

export const FALLBACK_NOTE =
  "fallback: GitHub's refusal carried no reset header, so this time is a guess that holds only this job; a re-run works once GitHub's real reset passes";

export class RateLimitStop extends Error {
  constructor(what, pool, reset, serverStatus = null, fallback = false) {
    super(
      serverStatus === null
        ? `${what} was not sent: GitHub's ${poolLabel(pool)} rate limit holds until ${resetLabel(reset)}${fallback ? ` (${FALLBACK_NOTE})` : ""}`
        : `${what} was not sent: GitHub answered HTTP ${serverStatus} with a Retry-After; no call to it before ${resetLabel(reset)}`,
    );
    this.name = "RateLimitStop";
    this.status = 429;
    this.rateLimited = true;
    this.pool = pool;
    this.reset = reset;
  }
}

const readsBody = (status, pool) => SIGNALS.statuses.includes(status) || pool === "graphql";

const bodyText = (response) =>
  response
    .clone()
    .text()
    .catch(() => "");

function requestCounts(headers) {
  const get = headerReader(headers);
  const [limit, remaining] = ["limit", "remaining"].map((name) =>
    Number(get(`x-ratelimit-${name}`)),
  );
  return { limit, remaining };
}

function atStopFloor(headers, stopFloor) {
  const { limit, remaining } = requestCounts(headers);
  return stopFloor !== null && remaining > 0 && remaining <= stopFloor * limit;
}

function stopReason({ pool, response, stopFloor, floored, server }) {
  const { status } = response;
  if (floored) {
    const { limit, remaining } = requestCounts(response.headers);
    return `left GitHub's ${poolLabel(pool)} ${remaining} of ${limit} requests, at or under its stop-floor share ${stopFloor} (status ${status})`;
  }
  return server
    ? `got a GitHub server error, HTTP ${status} with a Retry-After`
    : `hit GitHub's ${poolLabel(pool)} rate limit (status ${status})`;
}

function appendIfPossible(path, line) {
  try {
    appendFileSync(path, line);
  } catch {}
}

let failing = false;
function failProcess() {
  process.exitCode = 1;
  if (!failing) {
    failing = true;
    process.once("exit", () => {
      process.exitCode = 1;
    });
  }
}

const STOP_LINE = /^([a-z_]+|\*) (\d{1,12})$/;
const STOP_FILE = process.env.RUNNER_TEMP
  ? join(process.env.RUNNER_TEMP, "api-budget", "stop")
  : null;

function holdUntil(stops, pool, reset) {
  stops.set(pool, Math.max(stops.get(pool) ?? 0, reset));
}

function readStops(path, log) {
  const stops = new Map();
  let text = "";
  try {
    text = path ? readFileSync(path, "utf8") : "";
  } catch (error) {
    if (error?.code !== "ENOENT") {
      log(
        `::error::the rate guard's stop file ${path} cannot be read (${error?.code ?? error?.message}), so every GitHub API pool counts as stopped`,
      );
      stops.set("*", MAX_RESET);
    }
  }
  for (const line of text.split("\n").slice(0, -1)) {
    const [, pool, reset] = STOP_LINE.exec(line) ?? [];
    if (pool) {
      holdUntil(stops, pool, Number(reset));
    }
  }
  return stops;
}

const CAUSE_LINE = /^([a-z_]+|\*) (\d{1,12}) (limit|server-5\d\d)$/;

function completeLines(path) {
  try {
    return path ? readFileSync(path, "utf8").split("\n").slice(0, -1) : [];
  } catch {
    return [];
  }
}

function readCauses(path) {
  return completeLines(path)
    .map((line) => CAUSE_LINE.exec(line))
    .filter(Boolean)
    .map(([, pool, reset, cause]) => ({ pool, reset: Number(reset), cause }));
}

function readFallbacks(path) {
  return new Set(completeLines(path).filter((line) => STOP_LINE.test(line)));
}

function serverHeld(causes, stops, pools, at) {
  const ending = at === null ? [] : [...new Set(pools)].filter((pool) => stops.get(pool) === at);
  let status = null;
  for (const pool of ending) {
    const own = causes.filter((c) => c.pool === pool && c.reset === at);
    if (!own.length || own.some((c) => c.cause === "limit")) {
      return null;
    }
    status = Number(own.at(-1).cause.slice("server-".length));
  }
  return status;
}

export function createRateLimitLatch(options = {}) {
  const {
    now = () => Date.now(),
    log = (line) => process.stdout.write(`${line}\n`),
    fail = failProcess,
    limits = () => apiLimitsOrBuiltIn({ log }),
    stopFile = STOP_FILE,
    sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
    hold = process.env.API_BUDGET_HOLD === "1",
    budgetMs = waitBudgetMs(),
  } = options;
  const patient = budgetMs > SERVER_RETRY_BUDGET_MS;
  const stops = readStops(stopFile, log);
  const causeFile = stopFile ? join(dirname(stopFile), "cause") : null;
  const causes = readCauses(causeFile);
  const fallbackFile = stopFile ? join(dirname(stopFile), "fallback") : null;
  const fallbacks = readFallbacks(fallbackFile);
  const low = new Map();
  const warned = new Set();
  let waited = 0;
  let config;
  function margin(pool, key, token) {
    if (config === undefined) {
      try {
        config = limits();
      } catch {
        config = apiLimits({ defaultsPath: null });
        log(
          "::warning::rate guard: rate-limits.json could not be read; the guard plans to its built-in defaults, the values that file ships",
        );
      }
    }
    const value = config?.[entryOf(pool, token)]?.[key];
    return typeof value === "number" ? value : null;
  }

  function until(url) {
    const at = Math.max(stops.get("*") ?? 0, stops.get(poolOf(url)) ?? 0);
    return at * 1000 > now() ? at : null;
  }

  const heldBy = (url, at) => (stops.get(poolOf(url)) === at ? poolOf(url) : "*");

  const serverStatus = (url) => serverHeld(causes, stops, [poolOf(url), "*"], until(url));

  const resetMs = (url) => {
    const at = until(url);
    return at === null ? null : Math.max(0, at * 1000 - now());
  };

  const waits = (url) => {
    const reset = resetMs(url);
    return reset !== null && waited + reset < budgetMs + 1000;
  };

  async function waitOut(url, method, wait = sleep) {
    if (!waits(url)) {
      return;
    }
    const reset = resetMs(url);
    const status = serverStatus(url);
    const reason =
      status === null
        ? "GitHub's rate limit to reset"
        : `GitHub's Retry-After on HTTP ${status} to pass`;
    log(
      `::notice::${method} ${url} waits ${Math.ceil(reset / 1000) + 1}s for ${reason} at ${resetLabel(until(url))}`,
    );
    waited += reset;
    await wait(reset + 1000);
  }

  function check(url, method = "GET") {
    const at = until(url);
    if (at === null) {
      return;
    }
    const status = serverStatus(url);
    const pool = heldBy(url, at);
    const stop = new RateLimitStop(
      `${method} ${url}`,
      pool,
      at,
      status,
      fallbacks.has(`${pool} ${at}`),
    );
    const title = status === null ? "" : " title=GitHub server error";
    if (hold) {
      log(`::notice${title}::${stop.message}; this step holds`);
    } else {
      log(`::error${title}::${stop.message}`);
      fail();
    }
    throw stop;
  }

  function writeStop(key, fallback) {
    if (!stopFile) {
      return "";
    }
    try {
      mkdirSync(dirname(stopFile), { recursive: true });
      appendFileSync(stopFile, `${key}\n`);
    } catch (error) {
      return `; the stop could not be recorded in the job's stop file (${error?.code ?? error?.message}), so later steps do not see it`;
    }
    if (fallback) {
      appendIfPossible(fallbackFile, `${key}\n`);
    }
    return "";
  }

  function recordStop({ pool, reset, reset_source }) {
    const key = `${pool} ${reset}`;
    const fallback = reset_source === "fallback";
    holdUntil(stops, pool, reset);
    if (fallback) {
      fallbacks.add(key);
    }
    return writeStop(key, fallback);
  }

  function recordEarlyStop(answer, options) {
    const stop = headerStop(answer, options);
    return stop && { ...stop, unrecorded: recordStop(stop) };
  }

  function recordVerdict(verdict, early) {
    const recorded = early?.pool === verdict.pool && early.reset === verdict.reset;
    return recorded ? early.unrecorded : recordStop(verdict);
  }

  function recordCause({ pool, reset }, cause, unrecorded) {
    causes.push({ pool, reset, cause });
    if (stopFile && !unrecorded) {
      appendIfPossible(causeFile, `${pool} ${reset} ${cause}\n`);
    }
  }

  function nextStep(url, { refused, floored, resend, unrecorded }) {
    if (!unrecorded && waits(url)) {
      if (resend && refused) {
        return { holds: true, outcome: "it is sent again after the reset" };
      }
      if (patient && floored) {
        return { holds: true, outcome: "the next call waits for the reset" };
      }
    }
    const holds = hold && !unrecorded;
    return { holds, outcome: `this step ${holds ? "holds" : "fails"}` };
  }

  async function reportStop(
    url,
    response,
    { method, resend, stopFloor, body, verdict, unrecorded },
  ) {
    const { status, headers } = response;
    const refused = await refusedForLimit(response);
    const floored = !refused && atStopFloor(headers, stopFloor);
    const server = !floored && serverErrorHold({ status, headers, body });
    recordCause(verdict, server ? `server-${status}` : "limit", unrecorded);
    const { holds, outcome } = nextStep(url, { refused, floored, resend, unrecorded });
    const what = stopReason({ pool: verdict.pool, response, stopFloor, floored, server });
    const level = `${holds ? "::notice" : "::error"}${server ? " title=GitHub server error" : ""}::`;
    log(
      `${level}${method} ${url} ${what}: no call to it before ${resetLabel(verdict.reset)} (${verdict.reset_source === "fallback" ? FALLBACK_NOTE : verdict.reset_source}); ${outcome}${unrecorded}`,
    );
    if (!holds) {
      fail();
    }
  }

  function warnLow(pool, headers) {
    if (warned.has(pool)) {
      return;
    }
    warned.add(pool);
    const { limit, remaining } = requestCounts(headers);
    log(
      `::warning::GitHub's ${pool} API has under its read floor left (${remaining} of ${limit}); reads continue`,
    );
  }

  async function observe(url, response, observeOptions = {}, extraOptions = {}) {
    const {
      method = "GET",
      token = undefined,
      resend = false,
      floorGraceMs = 0,
    } = typeof observeOptions === "object" && observeOptions !== null
      ? observeOptions
      : { ...extraOptions, method: observeOptions ?? "GET" };
    const { status, headers } = response;
    const pool = poolOf(url);
    const stopFloor = margin(pool, "stop-floor", token);
    const options = {
      now: now(),
      readFloor: margin(pool, "read-floor", token),
      stopFloor,
      floorGraceMs,
    };
    const early = recordEarlyStop({ url, status, headers }, options);
    const classifiesBody = readsBody(status, pool);
    const body = classifiesBody || status >= 500 ? await bodyText(response) : null;
    const verdict = classify({ url, status, headers, body: classifiesBody ? body : null }, options);
    low.set(pool, verdict.low);
    if (verdict.latched) {
      const unrecorded = recordVerdict(verdict, early);
      await reportStop(url, response, { method, resend, stopFloor, body, verdict, unrecorded });
    } else if (verdict.low) {
      warnLow(pool, headers);
    }
    return verdict;
  }

  return {
    until,
    waits,
    check,
    observe,
    reload() {
      for (const [pool, reset] of readStops(stopFile, log)) {
        holdUntil(stops, pool, reset);
      }
      causes.push(...readCauses(causeFile));
      for (const key of readFallbacks(fallbackFile)) {
        fallbacks.add(key);
      }
    },
    serverStatus,
    belowFloor: (url) => Boolean(low.get(poolOf(url))),
    waitOut,
    guard: (fetchImpl, { token, sleep: wait, floorGraceMs = 0 } = {}) => {
      const send = countRequests(fetchImpl, { token });
      async function attempt(url, init, again) {
        await waitOut(url, init.method ?? "GET", wait);
        check(url, init.method);
        if (isContentWrite(url, init.method, init.body)) {
          recordContentWrite({ at: Math.floor(now() / 1000) });
        }
        const response = await send(url, init);
        await observe(url, response, {
          method: init.method,
          token,
          resend: Boolean(init[RESEND]) || again,
          floorGraceMs,
        });
        return response;
      }
      return countsRequests(async function guarded(url, init = {}) {
        const method = String(init.method ?? "GET").toUpperCase();
        const again = patient && method === "GET" && init[RESEND] === undefined;
        const response = await attempt(url, init, again);
        if (!again || !waits(url) || !(await refusedForLimit(response))) {
          return response;
        }
        await response.body?.cancel().catch(() => {});
        return attempt(url, init, false);
      });
    },
  };
}

export const DISPATCH_FLOOR_GRACE_MS = 10 * 60 * 1000;

export const rateLimitLatch = createRateLimitLatch();

export function budgetLatch(token, latch = rateLimitLatch) {
  return {
    ...latch,
    guard: (fetchImpl, options = {}) => latch.guard(fetchImpl, { ...options, token }),
  };
}
