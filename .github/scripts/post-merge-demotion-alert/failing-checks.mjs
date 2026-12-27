import { execFileSync } from "node:child_process";
import process from "node:process";

import { isMainModule } from "../lib/step-runtime.mjs";
import {
  AGGREGATE_JOBS,
  GATE_ALIAS,
  GATE_CHECK,
} from "../maintenance-reconcile-lost-runs/infra-failure.mjs";

const AGGREGATOR_STEP = "Aggregate hygiene results";
const BRANCH_WIDE_GATES = new Set(["gitleaks failed"]);
const FAILED = new Set(["failure", "timed_out", "cancelled", "startup_failure", "action_required"]);

export const RENAMED_JOBS = Object.freeze({
  "select-tests": "Select Tests",
  "lint-repo": "Lint Repo",
  "lint-repo-tree": "Lint Repo Tree",
  "lint-shell": "Lint Shell",
  "check-plugins": "Check Plugins",
  "check-hook-budget-linux": "Check Hook Budget Linux",
  "check-catalog": "Check Catalog",
  "check-skills": "Check Skills",
  "test-bash": "Test Bash",
  "test-python": "Test Python",
  "test-node": "Test Node",
  "check-tests": "Check Tests",
  "check-hook-budget-windows": "Check Hook Budget Windows",
});
const JOB_NAME = /^([a-z-]+)( \(.*\))?$/;
const SHARD_COLLAPSED_JOBS = new Set(["Lint Shell"]);
const checkName = (name) => {
  const raw = String(name);
  const match = JOB_NAME.exec(raw);
  const display =
    match !== null && Object.hasOwn(RENAMED_JOBS, match[1])
      ? `${RENAMED_JOBS[match[1]]}${match[2] ?? ""}`
      : raw;
  const collapsed = /^(.+) \([^)]+\)$/.exec(display);
  return collapsed !== null && SHARD_COLLAPSED_JOBS.has(collapsed[1]) ? collapsed[1] : display;
};

function checksForFailedJob(job, annotations, baseline) {
  const gates = (annotations[job.id] ?? [])
    .filter((a) => a.annotation_level === "failure" && (a.title ?? "").length > 0)
    .map((a) => a.title);
  const failedSteps = (Array.isArray(job.steps) ? job.steps : []).filter((step) =>
    ["failure", "timed_out", "cancelled"].includes(step.conclusion),
  );
  const unknownSteps = gates.length > 0 && failedSteps.length === 0;
  const name = checkName(job.name);
  const out = [];
  if (
    gates.length === 0 ||
    failedSteps.some((step) => step.name !== AGGREGATOR_STEP) ||
    (unknownSteps && !baseline)
  ) {
    out.push(name);
  }
  for (const gate of gates) {
    if (!BRANCH_WIDE_GATES.has(gate)) out.push(`${name}: ${gate}`);
  }
  return out;
}

export function failingChecks(jobs, annotations = {}, { baseline = false } = {}) {
  const listed = jobs.filter((job) => FAILED.has(job.conclusion));
  const failed = listed.some((job) => job.name === GATE_CHECK)
    ? listed.filter((job) => job.name !== GATE_ALIAS)
    : listed;
  const checks = failed.length === 0 ? ["pr-require-checks.yml: no failed jobs"] : [];
  for (const job of failed) {
    if (AGGREGATE_JOBS.has(job.name) && failed.length > 1) continue;
    checks.push(...checksForFailedJob(job, annotations, baseline));
  }
  return [...new Set(checks)];
}

const ghLines = (args) =>
  execFileSync("gh", ["api", ...args], { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] })
    .split("\n")
    .filter((line) => line.trim() !== "")
    .map((line) => JSON.parse(line));

export function attemptFailingChecks(
  repo,
  runId,
  attempt,
  { baseline = false, api = ghLines } = {},
) {
  const jobs = api([
    "--paginate",
    `repos/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs?per_page=100`,
    "--jq",
    ".jobs[] | @json",
  ]);
  const annotations = {};
  for (const job of jobs.filter((j) => FAILED.has(j.conclusion))) {
    annotations[job.id] = api([
      `repos/${repo}/check-runs/${job.id}/annotations?per_page=100`,
      "--jq",
      ".[] | @json",
    ]);
  }
  return failingChecks(jobs, annotations, { baseline });
}

function main(argv = process.argv.slice(2), env = process.env) {
  const [runId, attempt, flag, ...rest] = argv;
  if (
    !/^[1-9][0-9]{0,14}$/.test(runId ?? "") ||
    !/^[1-9][0-9]*$/.test(attempt ?? "") ||
    ![undefined, "--baseline"].includes(flag) ||
    rest.length > 0
  ) {
    throw new Error("usage: failing-checks.mjs <run id> <attempt> [--baseline]");
  }
  if (!/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(env.GITHUB_REPOSITORY ?? "")) {
    throw new Error("GITHUB_REPOSITORY is not owner/repo");
  }
  const checks = attemptFailingChecks(env.GITHUB_REPOSITORY, runId, attempt, {
    baseline: flag === "--baseline",
  });
  if (checks.length > 0) process.stdout.write(`${checks.join("\n")}\n`);
}

if (isMainModule(import.meta.url)) {
  try {
    main();
  } catch (error) {
    console.error(`::error::failing-checks: ${error.message}`);
    process.exitCode = 1;
  }
}
