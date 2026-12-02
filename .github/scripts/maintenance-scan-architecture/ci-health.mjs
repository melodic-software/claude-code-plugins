import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { budgetedClient } from "../lib/github-rest.mjs";

export const WINDOW_DAYS = 14;
const PER_PAGE = 100;
const DAY = 86_400_000;

const median = (values) => {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};

const seconds = (run) => (Date.parse(run.updated_at) - Date.parse(run.run_started_at)) / 1000;

const countBy = (runs, key) => {
  const counts = {};
  for (const run of runs) counts[run[key]] = (counts[run[key]] ?? 0) + 1;
  return counts;
};

function statsOf(runs) {
  const byCreated = [...runs].sort((a, b) => Date.parse(a.created_at) - Date.parse(b.created_at));
  const half = Math.floor(byCreated.length / 2);
  return {
    sample: runs.length,
    window_used: `${byCreated[0].created_at}..${byCreated.at(-1).created_at}`,
    failure_ratio: runs.filter((run) => run.conclusion === "failure").length / runs.length,
    conclusions: countBy(runs, "conclusion"),
    median_seconds: median(runs.map(seconds)),
    trend: half === 0 ? null : { older_median_seconds: median(byCreated.slice(0, half).map(seconds)), newer_median_seconds: median(byCreated.slice(-half).map(seconds)) },
    retried: runs.filter((run) => run.run_attempt > 1).length,
  };
}

export function healthOf(workflow, { total_count: total, workflow_runs: runs }) {
  const row = { name: workflow.name, path: workflow.path, total_count: total, sample: runs.length };
  if (runs.length === 0) return { ...row, gap: `no completed runs in the last ${WINDOW_DAYS} days` };
  const byEvent = Object.groupBy(runs, (run) => run.event);
  return {
    ...row,
    ...statsOf(runs),
    deliberate_stops: "unknown",
    by_event: Object.fromEntries(Object.keys(byEvent).sort().map((event) => [event, statsOf(byEvent[event])])),
  };
}

export async function readHealth({ call, repository, now }) {
  const listing = await call("GET", `/repos/${repository}/actions/workflows?per_page=${PER_PAGE}`);
  if (!listing || listing.workflows.length < listing.total_count) throw new Error(`the workflow listing returned ${listing?.workflows.length ?? 0} of ${listing?.total_count ?? "unknown"} workflows`);
  const since = new Date(now - WINDOW_DAYS * DAY).toISOString().slice(0, 10);
  const rows = [];
  for (const workflow of listing.workflows) {
    const runs = await call("GET", `/repos/${repository}/actions/workflows/${workflow.id}/runs?status=completed&created=${encodeURIComponent(`>=${since}`)}&exclude_pull_requests=true&per_page=${PER_PAGE}`);
    if (!runs) throw new Error(`the runs of ${workflow.path} were not found`);
    rows.push(healthOf(workflow, runs));
  }
  return {
    coverage: `sample: per workflow, its newest ${PER_PAGE} completed runs created since ${since}; window_used is the span of that sample, total_count the runs the window holds; by_event splits the sample by each run's event; deliberate_stops is unknown, since a run's listing carries its conclusion and not the step that ended it, so a by-design stop counts as a failure`,
    generated_at: new Date(now).toISOString(),
    since,
    workflows: rows,
  };
}

export async function main(argv, env, { call = budgetedClient(env, { budget: 150 }), now = Date.now(), log = console.log } = {}) {
  const [out] = argv;
  if (!out) {
    console.error("usage: ci-health.mjs <output file>");
    return 2;
  }
  try {
    const health = await readHealth({ call, repository: env.REPOSITORY, now });
    mkdirSync(dirname(out), { recursive: true });
    writeFileSync(out, `${JSON.stringify(health, null, 2)}\n`);
    log(`::notice::CI health for ${health.workflows.length} workflows is in ${out} for the scan`);
    if (env.GITHUB_OUTPUT) writeFileSync(env.GITHUB_OUTPUT, "written=true\n", { flag: "a" });
  } catch (error) {
    rmSync(out, { force: true });
    log(`::warning::CI health was not read (${String(error?.message ?? error).split("\n")[0]}), so the scan ranks without it`);
  }
  return 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2), process.env).then((code) => {
    process.exitCode = code;
  });
}
