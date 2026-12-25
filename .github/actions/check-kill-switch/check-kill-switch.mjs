import { randomUUID } from "node:crypto";
import { appendFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { budgetPolicy, clean, firstLine, gateDecision, show } from "./budget-policy.mjs";
import { stopRecordLine } from "./stop-record.mjs";

export { budgetStops, deferGate, projectionGate, startGateShare } from "./budget-policy.mjs";

const READ_TIMEOUT_MS = 10_000;

const OPTION_SPECS = [
  ["value", "KILL_SWITCH_VALUE", ""],
  ["repo-value", "REPO_KILL_SWITCH_VALUE", ""],
  ["budget", "BUDGET_CHECK", "false"],
  ["project", "PROJECT_CHECK", "false"],
  ["defer", "DEFER_CHECK", "false"],
  ["defer-minutes", "DEFER_MINUTES", ""],
  ["defer-job", "DEFER_JOB", ""],
  ["resolved-config", "RESOLVED_CONFIG", ""],
  ["wait-seconds", "WAIT_SECONDS", ""],
  ["stop-notice", "STOP_NOTICE", ""],
  ["lane", "LANE", ""],
  ["base-path", "BASE_PATH", ".base"],
  ["standards-path", "STANDARDS_DIR", ""],
  ["force", "FORCE", "false"],
  ["done-job", "DONE_JOB", ""],
];

export function resolveKillSwitchEnv(rawEnv) {
  const raw = String(rawEnv.OPTIONS_JSON ?? "").trim();
  if (!raw || raw === "{}") return rawEnv;
  const parsed = JSON.parse(raw);
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("options-json must be a JSON object");
  }
  if (Object.hasOwn(parsed, "token")) {
    throw new Error(
      'Secret input "token" must be passed as a dedicated input, not via options-json',
    );
  }
  const merged = { ...rawEnv };
  for (const [key, envVar, defaultValue] of OPTION_SPECS) {
    const legacy = rawEnv[envVar] ?? "";
    if (legacy !== "" && legacy !== defaultValue) continue;
    if (Object.hasOwn(parsed, key) && parsed[key] !== undefined && parsed[key] !== null) {
      merged[envVar] = String(parsed[key]);
    }
  }
  return merged;
}

export function checkKillSwitch(value, repoValue) {
  return value === "true" && repoValue === "true"
    ? { proceed: "true", reason: "ok", cause: "ok" }
    : { proceed: "false", reason: "kill-switch", cause: "switch" };
}

const HEADERS = ["limit", "remaining", "reset", "used", "resource"];

export function readingOf(headers, body) {
  const header = Object.fromEntries(
    HEADERS.map((name) => [name, headers?.get?.(`x-ratelimit-${name}`) ?? null]),
  );
  const fromHeaders = Object.fromEntries(
    ["limit", "remaining", "reset"].map((name) => [
      name,
      /^\d+$/.test(header[name] ?? "") ? Number(header[name]) : Number.NaN,
    ]),
  );
  const core = body?.resources?.core ?? null;
  const reading = Object.values(fromHeaders).every(Number.isFinite)
    ? { ...fromHeaders, source: "headers" }
    : {
        limit: Number(core?.limit),
        remaining: Number(core?.remaining),
        reset: Number(core?.reset),
        source: "body",
      };
  return { reading, header, core };
}

const DEFAULT_WAIT_S = 60;
const whole = (value) => (/^\d+$/.test(value ?? "") ? Number(value) : Number.NaN);

function refusal(response, now, title) {
  const { status, headers } = response;
  const header = (name) => headers?.get?.(name) ?? null;
  const [retryAfter, remaining, headerReset] = [
    header("retry-after"),
    header("x-ratelimit-remaining"),
    header("x-ratelimit-reset"),
  ];
  if (status !== 403 && status !== 429 && retryAfter === null && remaining !== "0") {
    return null;
  }
  const wait = Number.isFinite(whole(retryAfter)) ? whole(retryAfter) : DEFAULT_WAIT_S;
  const reset = whole(headerReset) > now ? whole(headerReset) : Math.ceil(now + wait);
  return {
    stop: true,
    reset,
    line: `::warning title=${title}::the GITHUB_TOKEN budget read was refused (HTTP ${status} ${show({ "retry-after": retryAfter, remaining, reset: headerReset })}); the lane stops until ${reset}`,
  };
}

export async function checkBudget({
  token,
  api,
  share,
  projection = null,
  now = Date.now() / 1000,
  fetchImpl = fetch,
  title = "start-gate",
  decide = (reading, at) => gateDecision({ share, projection, title }, reading, at),
} = {}) {
  if (!token) {
    return {
      stop: false,
      line: `::warning title=${title}::no token to read the GITHUB_TOKEN budget; the lane proceeds`,
    };
  }
  const { GITHUB_API_URL, githubHeaders } = await import(
    "../../scripts/lib/github-request-core.mjs"
  );
  try {
    const response = await fetchImpl(`${api ?? GITHUB_API_URL}/rate_limit`, {
      headers: githubHeaders(token),
      signal: AbortSignal.timeout(READ_TIMEOUT_MS),
    });
    const refused = refusal(response, now, title);
    if (refused) {
      return refused;
    }
    if (!response.ok) {
      throw new Error(`HTTP ${response.status}`);
    }
    const { reading, header, core } = readingOf(
      response.headers,
      await response.json().catch(() => null),
    );
    if (![reading.limit, reading.remaining, reading.reset].every(Number.isFinite)) {
      throw new Error(
        "neither the headers nor the body's resources.core carry limit, remaining and reset",
      );
    }
    return decide({ ...reading, header, core }, now);
  } catch (error) {
    return {
      stop: false,
      line: `::warning title=${title}::the GITHUB_TOKEN budget was not read (${clean(error?.message ?? error)}); the lane proceeds`,
    };
  }
}

export function stopNotice(template, { reason, cause, reset }) {
  if (!template) return null;
  const why =
    cause === "budget"
      ? `the GITHUB_TOKEN budget is low until ${reset} (epoch seconds), which stops`
      : LANE_CAUSES.includes(cause)
        ? "the lane's lanes block stops"
        : "the lanes kill switch stops";
  const fields = { why, reason, cause };
  return `::notice::${template.replace(/\{(why|reason|cause)\}/g, (_, name) => fields[name]).replace(/[\r\n]+/g, " ")}`;
}

const isoOf = (seconds) => new Date(seconds * 1000).toISOString().replace(".000Z", "Z");

export function writeOutputs(outputs, outputPath = process.env.GITHUB_OUTPUT) {
  if (!outputPath) {
    throw new Error("GITHUB_OUTPUT is not set");
  }
  let text = "";
  for (const [name, value] of Object.entries(outputs)) {
    const delimiter = `ghadelimiter_${randomUUID()}`;
    const body = String(value);
    if (body.includes(delimiter)) {
      throw new Error(`output ${name} contains its delimiter`);
    }
    text += `${name}<<${delimiter}\n${body}\n${delimiter}\n`;
  }
  appendFileSync(outputPath, text);
}

async function waitBudget(value, log) {
  if (!value) return 0;
  try {
    const { SERVER_RETRY_BUDGET_MS, waitBudgetMs } = await import(
      "../log-api-budget/rate-guard.mjs"
    );
    const ms = waitBudgetMs(value);
    return ms > SERVER_RETRY_BUDGET_MS ? ms : 0;
  } catch (error) {
    log(
      `::warning title=start-gate::the wait budget could not be read (${clean(error?.code ?? error?.message)}); a budget stop does not wait`,
    );
    return 0;
  }
}

const LANE_CAUSES = ["lane-off", "at-cap", "not-due"];
const stopOutputs = (cause, reset = "") => ({
  proceed: "false",
  reason: "kill-switch",
  cause,
  reset: String(reset),
});

async function readLane(env, log) {
  const gate = await import("./lane-gate.mjs");
  try {
    const settings = await gate.readLaneSettings({
      basePath: env.BASE_PATH || ".base",
      lane: env.LANE,
    });
    return { gate, settings, force: gate.forced(env) };
  } catch (error) {
    log(
      `::warning title=lane-gate::the lanes.${clean(env.LANE)} block could not be read (${firstLine(error)}), so the lane stops as if it were off`,
    );
    return { gate, settings: null, force: false };
  }
}

async function laneCall(env) {
  const [{ budgetedClient }, { CALL_BUDGET }] = await Promise.all([
    import("../../scripts/lib/github-rest.mjs"),
    import("./lane-gate.mjs"),
  ]);
  return budgetedClient(
    { GITHUB_TOKEN: env.BUDGET_TOKEN, GITHUB_API_URL: env.GITHUB_API_URL || undefined },
    { budget: CALL_BUDGET },
  );
}

async function evaluateStartGate(env, policy, { fetchImpl, now, log, sleep }) {
  if (!(await policy.ready("start", { project: env.PROJECT_CHECK === "true" }))) return null;
  const decide = (reading, at) => policy.decide("start", reading, at);
  const read = () =>
    checkBudget({
      token: env.BUDGET_TOKEN,
      api: env.GITHUB_API_URL || undefined,
      now: now() / 1000,
      fetchImpl,
      decide,
    });
  const stoppedAt = Math.floor(now() / 1000);
  let budget = await read();
  log(budget.line);
  const waitMs = budget.stop ? Math.max(0, budget.reset * 1000 - now()) + 1000 : 0;
  if (budget.stop && waitMs <= (await waitBudget(env.WAIT_SECONDS, log))) {
    const seconds = Math.ceil(waitMs / 1000);
    log(
      `::notice title=start-gate::the GITHUB_TOKEN budget stops this start until ${budget.reset}; it waits ${seconds}s for the reset, then reads the budget once more`,
    );
    await sleep(waitMs);
    budget = await read();
    log(budget.line);
    if (!budget.stop) {
      log(
        `::notice title=start-gate::started after the reset: the start the budget stopped at ${stoppedAt} goes ahead after a ${seconds}s wait`,
      );
    }
  }
  return budget.stop ? stopOutputs("budget", budget.reset) : null;
}

async function evaluateDeferGate(env, policy, { fetchImpl, now, log }) {
  if (env.RUN_ATTEMPT !== "1") {
    log(
      `check-kill-switch: run attempt ${clean(env.RUN_ATTEMPT || "unknown")} is not the first, so it never defers`,
    );
    return null;
  }
  if (
    !(await policy.ready("defer", { minutes: env.DEFER_MINUTES ?? "", job: env.DEFER_JOB ?? "" }))
  )
    return null;
  const decide = (reading, at) => policy.decide("defer", reading, at);
  const budget = await checkBudget({
    token: env.BUDGET_TOKEN,
    api: env.GITHUB_API_URL || undefined,
    now: now() / 1000,
    fetchImpl,
    title: "defer-gate",
    decide,
  });
  log(budget.line);
  if (!budget.stop) return null;
  const why = budget.why ?? "the budget read was refused";
  log(
    `::notice title=defer::deferred until the GITHUB_TOKEN window resets at ${budget.reset} (${isoOf(budget.reset)}): ${why}; cause=defer, so a later run after the reset does this work`,
  );
  return stopOutputs("defer", budget.reset);
}

async function evaluateLaneGate(env, lane, { call, now, log }) {
  const reads = lane.settings.maxOpen !== null || Boolean(env.DONE_JOB);
  const { cause, ...counted } = await lane.gate.laneGate({
    settings: lane.settings,
    force: lane.force,
    call: call ?? (reads ? await laneCall(env).catch(() => null) : null),
    repository: env.REPOSITORY,
    workflow: `${env.LANE}.yml`,
    doneJob: env.DONE_JOB || "",
    now: now(),
    log,
  });
  return { counted, stopResult: cause ? stopOutputs(cause) : null };
}

function buildLaneOutputs(env, lane, counted) {
  if (!env.LANE) return {};
  return {
    enabled: lane?.settings ? String(lane.settings.enabled) : "",
    "every-days": lane?.settings?.everyDays ?? "",
    "max-open": lane?.settings?.maxOpen ?? "",
    open: counted.open ?? "",
    "last-run": counted.lastRun ? JSON.stringify(counted.lastRun) : "",
  };
}

function recordStopOutcome(env, result, log) {
  try {
    log(
      stopRecordLine({
        pool: result.reset ? "core" : null,
        cause: result.cause,
        reset: result.reset ? Number(result.reset) : null,
      }),
    );
  } catch (error) {
    log(
      `::warning title=stop-record::the stop was not recorded (${clean(error?.message ?? error)}); its outputs stand`,
    );
  }
  const notice = stopNotice(env.STOP_NOTICE, result);
  if (notice) log(notice);
}

function isLaneDisabled(lane) {
  return Boolean(lane && (lane.settings === null || (!lane.settings.enabled && !lane.force)));
}

async function runBudgetAndLaneGates({ env, policy, lane, result, deps }) {
  let current = result;
  if (current.proceed === "true" && env.BUDGET_CHECK === "true") {
    current = (await evaluateStartGate(env, policy, deps)) ?? current;
  }
  if (current.proceed === "true" && env.DEFER_CHECK === "true") {
    current = (await evaluateDeferGate(env, policy, deps)) ?? current;
  }
  let counted = { open: null, lastRun: null };
  if (current.proceed === "true" && lane) {
    const laneOutcome = await evaluateLaneGate(env, lane, deps);
    counted = laneOutcome.counted;
    if (laneOutcome.stopResult) current = laneOutcome.stopResult;
  }
  return { result: current, counted };
}

export async function main(
  rawEnv = process.env,
  {
    fetchImpl = fetch,
    now = Date.now,
    log = (line) => console.log(line),
    rateLimits,
    sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
    call,
  } = {},
) {
  const env = resolveKillSwitchEnv(rawEnv);
  const policy = budgetPolicy({
    resolvedPath: env.RESOLVED_CONFIG ?? "",
    defaultsPath: rateLimits,
    log,
  });
  let initial = {
    ...checkKillSwitch(env.KILL_SWITCH_VALUE, env.REPO_KILL_SWITCH_VALUE),
    reset: "",
  };
  const lane = initial.proceed === "true" && env.LANE ? await readLane(env, log) : null;
  if (isLaneDisabled(lane)) initial = stopOutputs("lane-off");
  const { result, counted } = await runBudgetAndLaneGates({
    env,
    policy,
    lane,
    result: initial,
    deps: { fetchImpl, now, log, sleep, call },
  });
  if (lane && LANE_CAUSES.includes(result.cause)) {
    log(lane.gate.stopNotice(result.cause, clean(env.LANE), lane.settings, counted));
  }
  writeOutputs({ ...result, ...buildLaneOutputs(env, lane, counted) }, env.GITHUB_OUTPUT);
  if (result.proceed === "false") recordStopOutcome(env, result, log);
  const resetSuffix = result.reset ? ` reset=${result.reset}` : "";
  log(
    `check-kill-switch: proceed=${result.proceed} reason=${result.reason} cause=${result.cause}${resetSuffix}`,
  );
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  main().catch((error) => {
    console.log(`::error title=check-kill-switch::${clean(error?.message ?? error)}`);
    process.exitCode = 1;
  });
}
