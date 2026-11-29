import { clean } from "./budget-policy.mjs";

export const DEFAULT_EVERY_DAYS = 1;
export const RUNS_PAGE = 100;
export const MAX_RUNS = 400;
export const CALL_BUDGET = 1000;
const DAY_MS = 86_400_000;

const dayOf = (ms) => Math.floor(ms / DAY_MS);
const isCount = (value) => Number.isSafeInteger(value) && value >= 0;

export function laneSettings(doc, lane) {
  const section = doc?.lanes?.[lane];
  if (section === null || typeof section !== "object" || Array.isArray(section)) throw new Error(`pr-pipeline.yaml has no lanes.${lane} block`);
  const maxOpen = section["max-open"] ?? null;
  if (maxOpen !== null && (!isCount(maxOpen) || typeof section["open-label"] !== "string" || section["open-label"] === "")) {
    throw new Error(`lanes.${lane}.max-open needs a non-negative integer and an open-label to count`);
  }
  return {
    enabled: section.enabled ?? true,
    everyDays: section["every-days"] ?? DEFAULT_EVERY_DAYS,
    maxOpen,
    openLabel: maxOpen === null ? null : section["open-label"],
  };
}

export async function readLaneSettings({ basePath, standardsDir, lane }) {
  const { configFromBase } = await import("../resolve-config/resolve-config.mjs");
  return laneSettings(configFromBase({ BASE_PATH: basePath, STANDARDS_DIR: standardsDir }), lane);
}

export const forced = (env) => env.EVENT_NAME === "workflow_dispatch" && env.FORCE === "true";

export function decide({ enabled, everyDays, maxOpen, open, lastRun, now, force = false }) {
  if (!enabled && !force) return "lane-off";
  if (maxOpen !== null && open >= maxOpen) return "at-cap";
  if (lastRun && !force && dayOf(now) - dayOf(lastRun.at) < everyDays) return "not-due";
  return null;
}

export async function countOpen(call, repository, label, cap) {
  let open = 0;
  for (let page = 1; open <= cap; page += 1) {
    const batch = (await call("GET", `/repos/${repository}/issues?state=open&labels=${encodeURIComponent(label)}&per_page=100&page=${page}`)) ?? [];
    open += batch.filter((item) => !item.pull_request).length;
    if (batch.length < 100) break;
  }
  return open;
}

export async function lastRun(call, repository, { workflow, doneJob, perPage = RUNS_PAGE, maxRuns = MAX_RUNS }) {
  for (let page = 1; (page - 1) * perPage < maxRuns; page += 1) {
    const listing = await call("GET", `/repos/${repository}/actions/workflows/${workflow}/runs?branch=main&status=completed&per_page=${perPage}&page=${page}`);
    const runs = listing?.workflow_runs ?? [];
    for (const run of runs) {
      const jobs = (await call("GET", `/repos/${repository}/actions/runs/${run.id}/jobs?filter=latest&per_page=100`))?.jobs ?? [];
      if (jobs.some((job) => job.name === doneJob && job.conclusion === "success")) {
        return { at: Date.parse(run.created_at), sha: run.head_sha, run: run.id };
      }
    }
    if (runs.length < perPage) return null;
  }
  return null;
}

export function stopNotice(cause, lane, settings, { open, lastRun }) {
  const why = {
    "lane-off": settings ? `lanes.${lane}.enabled is false` : `lanes.${lane} could not be read`,
    "at-cap": `${open ?? "an uncounted number of"} open \`${settings?.openLabel}\` issue(s) reach lanes.${lane}.max-open ${settings?.maxOpen}`,
    "not-due": lastRun ? `fewer than lanes.${lane}.every-days ${settings?.everyDays} day(s) passed since run ${lastRun.run}` : "the last run could not be read",
  }[cause];
  return `::notice title=lane-gate::${why}, so the lane stops (cause ${cause})`;
}

export async function laneGate({ settings, force, call, repository, workflow, doneJob, now, log = () => {} }) {
  const state = { open: null, lastRun: null };
  const stop = (cause) => ({ cause, ...state });
  if (settings.maxOpen !== null) {
    if (settings.maxOpen === 0) return stop("at-cap");
    try {
      state.open = await countOpen(call, repository, settings.openLabel, settings.maxOpen);
    } catch (error) {
      log(`::warning title=lane-gate::the open \`${settings.openLabel}\` issues were not counted (${clean(String(error?.message ?? error).split("\n")[0])}); the lane stops at-cap`);
      return stop("at-cap");
    }
    if (decide({ ...settings, open: state.open, lastRun: null, now, force }) === "at-cap") return stop("at-cap");
  }
  if (doneJob) {
    try {
      state.lastRun = await lastRun(call, repository, { workflow, doneJob });
    } catch (error) {
      log(`::warning title=lane-gate::the last run whose ${doneJob} job succeeded was not read (${clean(String(error?.message ?? error).split("\n")[0])}); the lane stops not-due`);
      return stop("not-due");
    }
  }
  return stop(decide({ ...settings, open: state.open, lastRun: state.lastRun, now, force }));
}
