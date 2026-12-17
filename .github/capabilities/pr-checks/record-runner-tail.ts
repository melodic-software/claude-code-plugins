import { spawnSync } from "node:child_process";
import { appendFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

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

export function buildTailRows(jobs: readonly JobRecord[]): readonly TailRow[] {
  const rows: TailRow[] = [];
  for (const job of jobs) {
    const name = job.name ?? "";
    if (!name || name === "CI Status" || name === "ci-status") {
      continue;
    }
    const started = parseIsoSeconds(job.started_at);
    const completed = parseIsoSeconds(job.completed_at);
    if (started === null || completed === null) {
      continue;
    }
    const steps = job.steps ?? [];
    let lastStepAt: number | null = null;
    for (const step of steps) {
      const stepCompleted = parseIsoSeconds(step.completed_at);
      if (stepCompleted !== null && (lastStepAt === null || stepCompleted > lastStepAt)) {
        lastStepAt = stepCompleted;
      }
    }
    if (lastStepAt === null) {
      continue;
    }
    const allStepsOk = steps.every(
      (step) => step.conclusion === "success" || step.conclusion === "skipped",
    );
    const stuck = job.conclusion === "cancelled" && allStepsOk;
    rows.push({
      name,
      workSeconds: lastStepAt - started,
      tailSeconds: completed - lastStepAt,
      outcome: stuck ? "cancelled-after-success" : (job.conclusion ?? "unknown"),
    });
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

export function main(): number {
  const runnerTemp = process.env.RUNNER_TEMP ?? "";
  const repo = process.env.GITHUB_REPOSITORY ?? "";
  const runId = process.env.GITHUB_RUN_ID ?? "";
  const attempt = process.env.GITHUB_RUN_ATTEMPT ?? "";
  const summaryPath = process.env.GITHUB_STEP_SUMMARY ?? "";

  const endpoint = `repos/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs?per_page=100`;
  const ghReadPath = join(runnerTemp, "gh-read.sh");
  const res = spawnSync("bash", ["-c", '. "$1" && gh_read "$2"', "bash", ghReadPath, endpoint], {
    encoding: "utf8",
    maxBuffer: 16 * 1024 * 1024,
  });

  let rows: readonly TailRow[] = [];
  if (res.status !== 0) {
    console.error("::warning::Could not read this attempt's jobs; no runner tails recorded.");
  } else {
    try {
      const payload = JSON.parse(res.stdout) as { readonly jobs?: readonly JobRecord[] };
      rows = buildTailRows(payload.jobs ?? []);
    } catch {
      console.error("::warning::Could not read this attempt's jobs; no runner tails recorded.");
    }
  }

  const table = formatTailTable(rows);
  if (summaryPath) {
    appendFileSync(summaryPath, table);
  }
  for (const notice of formatStuckNotices(rows)) {
    console.log(notice);
  }
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
