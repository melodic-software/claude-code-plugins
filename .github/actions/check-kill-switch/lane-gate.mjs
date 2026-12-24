import { firstLine } from "./budget-policy.mjs";

export const DEFAULT_EVERY_DAYS = 1;
export const RUNS_PAGE = 100;
export const MAX_RUNS = 400;
export const CALL_BUDGET = 1000;
const DAY_MS = 86_400_000;
const SHA40 = /^[0-9a-f]{40}$/;
const OPEN_KINDS = ["issues", "all"];
const KIND_NOUNS = { issues: "issue(s)", all: "issue(s) and pull request(s)" };
const failedHeadArtifact = (lane, sha) => `${lane}-failed-${sha}`;

const dayOf = (ms) => Math.floor(ms / DAY_MS);
const isCount = (value) => Number.isSafeInteger(value) && value >= 0;

function validateLaneSection(section, lane) {
  if (section === null || typeof section !== "object" || Array.isArray(section)) {
    throw new Error(`automation-lanes.json has no lanes.${lane} block`);
  }
  if (section.enabled !== undefined && typeof section.enabled !== "boolean") {
    throw new Error(`lanes.${lane}.enabled must be a boolean`);
  }
  if (
    section["every-days"] !== undefined &&
    (!Number.isSafeInteger(section["every-days"]) || section["every-days"] < 1)
  ) {
    throw new Error(`lanes.${lane}.every-days must be a positive integer`);
  }
}

export function laneSettings(doc, lane) {
  const section = doc?.lanes?.[lane];
  validateLaneSection(section, lane);
  const maxOpen = section["max-open"] ?? null;
  if (
    maxOpen !== null &&
    (!isCount(maxOpen) || typeof section["open-label"] !== "string" || section["open-label"] === "")
  ) {
    throw new Error(
      `lanes.${lane}.max-open needs a non-negative integer and an open-label to count`,
    );
  }
  const openKind = section["open-kind"] ?? "issues";
  if (!OPEN_KINDS.includes(openKind))
    throw new Error(`lanes.${lane}.open-kind must be one of ${OPEN_KINDS.join(", ")}`);
  return {
    enabled: section.enabled ?? true,
    everyDays: section["every-days"] ?? DEFAULT_EVERY_DAYS,
    maxOpen,
    openLabel: maxOpen === null ? null : section["open-label"],
    openKind,
  };
}

export async function readLaneSettings({ basePath, lane }) {
  const { readLaneConfig } = await import("../../scripts/lib/lane-config.mjs");
  return laneSettings(readLaneConfig(basePath), lane);
}

export const forced = (env) => env.EVENT_NAME === "workflow_dispatch" && env.FORCE === "true";

export function decide({ enabled, everyDays, maxOpen, open, lastRun, now, force = false }) {
  if (!enabled && !force) return "lane-off";
  if (maxOpen !== null && open >= maxOpen) return "at-cap";
  if (lastRun && !force && dayOf(now) - dayOf(lastRun.at) < everyDays) return "not-due";
  return null;
}

export async function countOpen(call, repository, label, cap, kind = "issues") {
  let open = 0;
  for (let page = 1; open <= cap; page += 1) {
    const batch =
      (await call(
        "GET",
        `/repos/${repository}/issues?state=open&labels=${encodeURIComponent(label)}&per_page=100&page=${page}`,
      )) ?? [];
    open += kind === "all" ? batch.length : batch.filter((item) => !item.pull_request).length;
    if (batch.length < 100) break;
  }
  return open;
}

export async function lastRun(
  call,
  repository,
  { workflow, doneJob, perPage = RUNS_PAGE, maxRuns = MAX_RUNS },
) {
  for (let page = 1; (page - 1) * perPage < maxRuns; page += 1) {
    const listing = await call(
      "GET",
      `/repos/${repository}/actions/workflows/${workflow}/runs?branch=main&status=completed&per_page=${perPage}&page=${page}`,
    );
    const runs = listing?.workflow_runs ?? [];
    for (const run of runs) {
      const jobs =
        (
          await call(
            "GET",
            `/repos/${repository}/actions/runs/${run.id}/jobs?filter=latest&per_page=100`,
          )
        )?.jobs ?? [];
      if (jobs.some((job) => job.name === doneJob && job.conclusion === "success")) {
        return { at: Date.parse(run.created_at), sha: run.head_sha, run: run.id };
      }
    }
    if (runs.length < perPage) return null;
  }
  return null;
}

async function hasFailedHead(call, repository, lane, sha) {
  const listing = await call(
    "GET",
    `/repos/${repository}/actions/artifacts?per_page=100&name=${encodeURIComponent(failedHeadArtifact(lane, sha))}`,
  );
  return (listing?.artifacts ?? []).some(
    (a) =>
      !a?.expired &&
      (!a.workflow_run ||
        (a.workflow_run.head_branch === "main" &&
          a.workflow_run.head_repository_id === a.workflow_run.repository_id)),
  );
}

function notDueReason(lane, settings, lastRun, failedSha) {
  if (failedSha) {
    return `${lane} already failed on ${failedSha}; scheduled runs skip this head until main advances or manual workflow_dispatch overrides`;
  }
  if (lastRun) {
    return `fewer than lanes.${lane}.every-days ${settings?.everyDays} day(s) passed since run ${lastRun.run}`;
  }
  return "the last run could not be read";
}

export function stopNotice(cause, lane, settings, { open, lastRun, failedSha = null }) {
  const why = {
    "lane-off": settings ? `lanes.${lane}.enabled is false` : `lanes.${lane} could not be read`,
    "at-cap": `${open ?? "an uncounted number of"} open \`${settings?.openLabel}\` ${KIND_NOUNS[settings?.openKind] ?? KIND_NOUNS.issues} reach lanes.${lane}.max-open ${settings?.maxOpen}`,
    "not-due": notDueReason(lane, settings, lastRun, failedSha),
  }[cause];
  return `::notice title=lane-gate::${why}, so the lane stops (cause ${cause})`;
}

async function checkFailedHead({ force, doneJob, failedHeadSha, workflow, call, repository, log }) {
  if (force || !doneJob || !SHA40.test(failedHeadSha)) return null;
  const lane = workflow.replace(/\.yml$/, "");
  try {
    return (await hasFailedHead(call, repository, lane, failedHeadSha)) ? failedHeadSha : null;
  } catch (error) {
    log(
      `::warning title=lane-gate::the failure checkpoint for ${lane} on ${failedHeadSha} was not read (${firstLine(error)}); proceeding`,
    );
    return null;
  }
}

export async function laneGate({
  settings,
  force,
  call,
  repository,
  workflow,
  doneJob,
  now,
  log = () => {},
  failedHeadSha = process.env.FAILED_HEAD_SHA ?? "",
}) {
  const state = { open: null, lastRun: null, failedSha: null };
  const stop = (cause) => ({ cause, ...state });
  if (settings.maxOpen !== null) {
    if (settings.maxOpen === 0) return stop("at-cap");
    try {
      state.open = await countOpen(
        call,
        repository,
        settings.openLabel,
        settings.maxOpen,
        settings.openKind,
      );
    } catch (error) {
      log(
        `::warning title=lane-gate::the open \`${settings.openLabel}\` ${KIND_NOUNS[settings.openKind]} were not counted (${firstLine(error)}); the lane stops at-cap`,
      );
      return stop("at-cap");
    }
    if (decide({ ...settings, open: state.open, lastRun: null, now, force }) === "at-cap")
      return stop("at-cap");
  }
  if (doneJob) {
    try {
      state.lastRun = await lastRun(call, repository, { workflow, doneJob });
    } catch (error) {
      log(
        `::warning title=lane-gate::the last run whose ${doneJob} job succeeded was not read (${firstLine(error)}); the lane stops not-due`,
      );
      return stop("not-due");
    }
  }
  const cause = decide({ ...settings, open: state.open, lastRun: state.lastRun, now, force });
  if (cause) return stop(cause);
  const failedSha = await checkFailedHead({
    force,
    doneJob,
    failedHeadSha,
    workflow,
    call,
    repository,
    log,
  });
  if (failedSha) {
    state.failedSha = failedSha;
    return stop("not-due");
  }
  return stop(null);
}
