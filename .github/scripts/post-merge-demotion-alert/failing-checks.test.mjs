import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { attemptFailingChecks, failingChecks, RENAMED_JOBS } from "./failing-checks.mjs";

const job = (id, name, conclusion, failedSteps = ["Run tests"]) => ({
  id,
  name,
  conclusion,
  steps: failedSteps.map((step) => ({ name: step, conclusion: "failure" })),
});

test("the demotion alert's failing checks are the shared vectors' (babysit_postmerge.py failing_checks runs them too)", () => {
  const { failing_checks: cases } = JSON.parse(
    readFileSync(new URL("./demotion-record.vectors.json", import.meta.url), "utf8"),
  );
  assert.ok(cases.length > 0);
  for (const { name, jobs, annotations, expect, expect_baseline: baseline } of cases) {
    assert.deepEqual(new Set(failingChecks(jobs, annotations)), new Set(expect), name);
    assert.deepEqual(
      new Set(failingChecks(jobs, annotations, { baseline: true })),
      new Set(baseline ?? expect),
      `${name} (baseline)`,
    );
  }
});

test("a run tested before the rename names its checks as one tested after it does", () => {
  const titled = { 7: [{ annotation_level: "failure", title: "typos failed" }] };
  assert.deepEqual(
    failingChecks(
      [
        job(1, "test-node", "failure"),
        job(2, "test-bash (3)", "failure"),
        job(7, "lint-repo", "failure", ["Aggregate hygiene results"]),
      ],
      titled,
    ),
    ["Test Node", "Test Bash (3)", "Lint Repo: typos failed"],
  );
  assert.deepEqual(failingChecks([job(1, "other-job", "failure")]), ["other-job"]);
});

test("sharded Lint Shell partitions collapse to Lint Shell so moving a failure across shards stays baseline-stable", () => {
  const shellcheck = {
    10: [{ annotation_level: "failure", title: "shellcheck failed" }],
    11: [{ annotation_level: "failure", title: "shellcheck failed" }],
    12: [{ annotation_level: "failure", title: "shellcheck failed" }],
  };
  const shard2 = failingChecks(
    [job(10, "Lint Shell (2/4)", "failure", ["Aggregate hygiene results"])],
    shellcheck,
  );
  const shard3 = failingChecks(
    [job(11, "Lint Shell (3/4)", "failure", ["Aggregate hygiene results"])],
    shellcheck,
  );
  const unsharded = failingChecks(
    [job(12, "Lint Shell", "failure", ["Aggregate hygiene results"])],
    shellcheck,
  );
  const preRename = failingChecks(
    [job(10, "lint-shell (2/4)", "failure", ["Aggregate hygiene results"])],
    shellcheck,
  );
  assert.deepEqual(shard2, ["Lint Shell: shellcheck failed"]);
  assert.deepEqual(shard3, shard2);
  assert.deepEqual(unsharded, shard2);
  assert.deepEqual(preRename, shard2);
  assert.deepEqual(
    failingChecks(
      [
        job(10, "Lint Shell (2/4)", "failure", ["Aggregate hygiene results"]),
        job(11, "Lint Shell (3/4)", "failure", ["Aggregate hygiene results"]),
      ],
      shellcheck,
    ),
    ["Lint Shell: shellcheck failed"],
  );
});

const RETIRED_RENAMED_JOBS = new Set(["lint-repo-tree"]);

test("each renamed job maps to its pr-require-checks.yml display name", () => {
  const yml = readFileSync(
    new URL("../../workflows/pr-require-checks.yml", import.meta.url),
    "utf8",
  );
  for (const [id, name] of Object.entries(RENAMED_JOBS)) {
    if (RETIRED_RENAMED_JOBS.has(id)) {
      continue;
    }
    assert.match(
      yml,
      new RegExp(
        `\\n  ${id}:\\n(?: {4}#.*\\n)* {4}name: ${name}(?: \\(\\$\\{\\{ matrix\\.partition \\}\\}\\))?\\n`,
      ),
      id,
    );
  }
});

test("ci-status beside another failed job adds nothing; alone it is the check", () => {
  assert.deepEqual(
    failingChecks([job(1, "ci-status", "failure"), job(2, "Lint Repo", "failure")]),
    ["Lint Repo"],
  );
  assert.deepEqual(failingChecks([job(1, "ci-status", "failure")]), ["ci-status"]);
});

test("CI Status and its ci-status alias are one check: nothing beside another failed job, CI Status alone", () => {
  const gate = job(1, "CI Status", "failure");
  const alias = job(9, "ci-status", "failure");
  assert.deepEqual(failingChecks([gate, alias, job(2, "Lint Repo", "failure")]), ["Lint Repo"]);
  assert.deepEqual(failingChecks([alias, gate]), ["CI Status"]);
  assert.deepEqual(failingChecks([job(1, "CI Status", "success"), alias]), ["ci-status"]);
});

test("a hygiene gate is its own check, and the all-branches gitleaks gate counts against no merge", () => {
  const aggregatorOnly = job(7, "Lint Repo", "failure", ["Aggregate hygiene results"]);
  const titled = (title) => ({ annotation_level: "failure", title });
  assert.deepEqual(failingChecks([aggregatorOnly], { 7: [titled("gitleaks failed")] }), []);
  assert.deepEqual(
    failingChecks([aggregatorOnly], { 7: [titled("typos failed"), titled("gitleaks failed")] }),
    ["Lint Repo: typos failed"],
  );
});

const GITLEAKS = { 7: [{ annotation_level: "failure", title: "gitleaks failed" }] };

test("a failed job listing no failed step is a check of its own; the full list keeps the gitleaks excuse", () => {
  const withSteps = (steps) => ({ id: 7, name: "Lint Repo", conclusion: "failure", steps });
  assert.deepEqual(failingChecks([withSteps([])], GITLEAKS), ["Lint Repo"]);
  assert.deepEqual(failingChecks([{ id: 7, name: "Lint Repo", conclusion: "failure" }], GITLEAKS), [
    "Lint Repo",
  ]);
  assert.deepEqual(
    failingChecks([withSteps([{ name: "Set up job", conclusion: "success" }])], GITLEAKS),
    ["Lint Repo"],
  );
  assert.deepEqual(
    failingChecks(
      [
        withSteps([
          { name: "Set up job", conclusion: "success" },
          { name: "Aggregate hygiene results", conclusion: "failure" },
        ]),
      ],
      GITLEAKS,
    ),
    [],
  );
  assert.deepEqual(
    failingChecks(
      [
        withSteps([
          { name: "Aggregate hygiene results", conclusion: "failure" },
          { name: "Test hygiene result aggregation", conclusion: "failure" },
        ]),
      ],
      GITLEAKS,
    ),
    ["Lint Repo"],
  );
});

test("the alert's two modes: a judged run counts a job with unknown steps whole, a baseline leaves it out", () => {
  const lint = (steps) => ({ id: 7, name: "Lint Repo", conclusion: "failure", steps });
  const lists = {
    empty: [],
    cut: [
      { name: "Set up job", conclusion: "success" },
      { name: "Check out", conclusion: "success" },
    ],
    full: [
      { name: "Set up job", conclusion: "success" },
      { name: "Aggregate hygiene results", conclusion: "failure" },
    ],
  };
  for (const [label, judged, base] of [
    ["empty", ["Lint Repo"], []],
    ["cut", ["Lint Repo"], []],
    ["full", [], []],
  ]) {
    assert.deepEqual(failingChecks([lint(lists[label])], GITLEAKS), judged, label);
    assert.deepEqual(
      failingChecks([lint(lists[label])], GITLEAKS, { baseline: true }),
      base,
      label,
    );
  }
  const real = lint([{ name: "Test hygiene result aggregation", conclusion: "failure" }]);
  assert.deepEqual(failingChecks([real], GITLEAKS, { baseline: true }), ["Lint Repo"]);
  const cancelled = { id: 9, name: "Test Bash", conclusion: "cancelled", steps: [] };
  assert.deepEqual(failingChecks([cancelled]), ["Test Bash"]);
  assert.deepEqual(failingChecks([]), ["pr-require-checks.yml: no failed jobs"]);
});

test("failing-checks.mjs reads each red job's annotations and applies the mode", () => {
  const calls = [];
  const jobs = [
    { id: 7, name: "Lint Repo", conclusion: "failure", steps: [] },
    { id: 8, name: "Test Node", conclusion: "success", steps: [] },
  ];
  const api = (args) => {
    calls.push(args.find((a) => a.startsWith("repos/")));
    return args.includes("--paginate")
      ? jobs
      : [{ annotation_level: "failure", title: "gitleaks failed" }];
  };
  assert.deepEqual(attemptFailingChecks("o/r", "42", "2", { api }), ["Lint Repo"]);
  assert.deepEqual(attemptFailingChecks("o/r", "42", "2", { api, baseline: true }), []);
  assert.deepEqual(calls.slice(0, 2), [
    "repos/o/r/actions/runs/42/attempts/2/jobs?per_page=100",
    "repos/o/r/check-runs/7/annotations?per_page=100",
  ]);
});

test("failing-checks.mjs names an aggregate gate job only when no other job failed", () => {
  const gate = { id: 1, name: "CI Status", conclusion: "failure", steps: [] };
  const alias = { id: 2, name: "ci-status", conclusion: "failure", steps: [] };
  const lane = { id: 3, name: "Lint Repo", conclusion: "failure", steps: [] };
  const checks = (jobs) => {
    const api = (args) =>
      args.includes("--paginate")
        ? jobs
        : [{ annotation_level: "failure", title: "markdownlint failed" }];
    return attemptFailingChecks("o/r", "42", "2", { api });
  };
  assert.deepEqual(checks([gate, alias, lane]), ["Lint Repo", "Lint Repo: markdownlint failed"]);
  assert.deepEqual(checks([gate, alias]), ["CI Status", "CI Status: markdownlint failed"]);
});
