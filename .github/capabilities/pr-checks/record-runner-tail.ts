import { spawnSync } from "node:child_process";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary } from "../../scripts/lib/step-runtime.mjs";

export interface JobStepRecord {
  readonly completed_at?: string | null;
  readonly conclusion?: string | null;
}

export interface JobRecord {
  readonly name?: string;
  readonly started_at?: string | null;
  readonly completed_at?: string | null;
  readonly conclusion?: string | null;
  readonly steps?: readonly JobStepRecord[];
}

export interface TailRow {
  readonly name: string;
  readonly workSeconds: number;
  readonly tailSeconds: number;
  readonly outcome: string;
}

function parseIsoSeconds(value: string | null | undefined): number | null {
  if (!value) {
    return null;
  }
  const ms = Date.parse(value);
  return Number.isNaN(ms) ? null : Math.floor(ms / 1000);
}

function latestStepCompletionSeconds(steps: readonly JobStepRecord[]): number | null {
  let lastStepAt: number | null = null;
  for (const step of steps) {
    const stepCompleted = parseIsoSeconds(step.completed_at);
    if (stepCompleted !== null && (lastStepAt === null || stepCompleted > lastStepAt)) {
      lastStepAt = stepCompleted;
    }
  }
  return lastStepAt;
}

function buildTailRow(job: JobRecord): TailRow | null {
  const name = job.name ?? "";
  if (!name || name === "CI Status" || name === "ci-status") {
    return null;
  }
  const started = parseIsoSeconds(job.started_at);
  const completed = parseIsoSeconds(job.completed_at);
  if (started === null || completed === null) {
    return null;
  }
  const steps = job.steps ?? [];
  const lastStepAt = latestStepCompletionSeconds(steps);
  if (lastStepAt === null) {
    return null;
  }
  const allStepsOk = steps.every(
    (step) => step.conclusion === "success" || step.conclusion === "skipped",
  );
  const stuck = job.conclusion === "cancelled" && allStepsOk;
  return {
    name,
    workSeconds: lastStepAt - started,
    tailSeconds: completed - lastStepAt,
    outcome: stuck ? "cancelled-after-success" : (job.conclusion ?? "unknown"),
  };
}

export function buildTailRows(jobs: readonly JobRecord[]): readonly TailRow[] {
  const rows: TailRow[] = [];
  for (const job of jobs) {
    const row = buildTailRow(job);
    if (row !== null) {
      rows.push(row);
    }
  }
  return rows;
}

export function formatTailTable(rows: readonly TailRow[]): string {
  const header = "| job | work s | tail s | conclusion |\n|---|---|---|---|\n";
  const body = rows
    .map((r) => `| ${r.name} | ${r.workSeconds} | ${r.tailSeconds} | ${r.outcome} |`)
    .join("\n");
  return body ? `${header}${body}\n` : `${header}\n`;
}

export function formatStuckNotices(rows: readonly TailRow[]): readonly string[] {
  return rows
    .filter((r) => r.outcome === "cancelled-after-success")
    .map(
      (r) =>
        `::notice title=cancelled-after-success::job=${r.name.replaceAll(" ", "")} tail_s=${r.tailSeconds}`,
    );
}

function readTailRows(ghReadPath: string, endpoint: string): readonly TailRow[] | null {
  const res = spawnSync("bash", ["-c", '. "$1" && gh_read "$2"', "bash", ghReadPath, endpoint], {
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
  });
  if (res.status !== 0) {
    return null;
  }
  try {
    const payload = JSON.parse(res.stdout) as { readonly jobs?: readonly JobRecord[] };
    return buildTailRows(payload.jobs ?? []);
  } catch {
    return null;
  }
}

export function main(): number {
  const runnerTemp = process.env.RUNNER_TEMP ?? "";
  const repo = process.env.GITHUB_REPOSITORY ?? "";
  const runId = process.env.GITHUB_RUN_ID ?? "";
  const attempt = process.env.GITHUB_RUN_ATTEMPT ?? "";
  const summaryPath = process.env.GITHUB_STEP_SUMMARY ?? "";

  const endpoint = `repos/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs?per_page=100`;
  const readRows = readTailRows(join(runnerTemp, "gh-read.sh"), endpoint);
  if (readRows === null) {
    process.stderr.write(
      "::warning::Could not read this attempt's jobs; no runner tails recorded.\n",
    );
  }

  const rows = readRows ?? [];
  const table = formatTailTable(rows);
  appendSummary(table, summaryPath);
  for (const notice of formatStuckNotices(rows)) {
    process.stdout.write(`${notice}\n`);
  }
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
