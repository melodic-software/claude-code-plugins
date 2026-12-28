// test-scope: .github/workflows/*.yml scripts/plugin-bundles/package.json
// test-scope: scripts/lane-transcripts/*
import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { LANE_STEP, LANE_WORKFLOWS } from "./pull.mjs";
import {
  fakeDeps,
  iso,
  MARKER,
  NOW,
  run,
  seedState,
  sinkDir,
  stateOf,
  workflowLines,
} from "./pull-fixtures.mjs";
import {
  annotation,
  caughtUp,
  DAYS,
  laneJob,
  laneRecord,
  laneRun,
  listedPage,
  metricsRow,
  outcomeDeps,
  sinkWithRows,
  stamp,
} from "./pull-outcomes-fixtures.mjs";
import { paths, query, readOutcomes, readRows, traceIdOf } from "./store.mjs";

test("the run-listing fake answers each captured GitHub filtered listing as GitHub did", () => {
  const captured = JSON.parse(
    readFileSync(path.join(import.meta.dirname, "pull-outcomes-listing.fixture.json"), "utf8"),
  );
  const answerTo = (pattern) => Object.entries(captured).find(([query]) => pattern.test(query))[1];
  assert.ok(
    answerTo(/created=2026-10-15[^&]*&status=completed&per_page=3&page=1$/).total_count > 1000,
    "page 1 reports the span's full count past the 1,000-run cap",
  );
  assert.deepEqual(
    answerTo(/per_page=100&page=11$/),
    { total_count: 0, workflow_runs: [] },
    "a page past the 1,000th run reports no count and no runs",
  );
  const seen = [
    ...new Map(
      Object.values(captured).flatMap((answer) => answer.workflow_runs.map((r) => [r.id, r])),
    ).values(),
  ];
  for (const [query, answer] of Object.entries(captured)) {
    const m = /created=([^&]+)&status=completed&per_page=(\d+)&page=(\d+)$/.exec(query);
    const fake = listedPage(seen, encodeURIComponent(m[1]), Number(m[3]), Number(m[2]));
    assert.deepEqual(fake.workflow_runs, answer.workflow_runs, query);
    assert.equal(fake.total_count, Math.min(answer.total_count, seen.length), query);
    for (const run of answer.workflow_runs)
      assert.deepEqual(new Set(Object.keys(laneRun(run.id))), new Set(Object.keys(run)), query);
  }
});

test("pull-outcomes copies each validated record from a lane run's job annotations, skipping forks, skipped jobs and records naming another run, and sets the row's failure class", () => {
  const sink = sinkWithRows([metricsRow(1, 501, "apply-changelog")]);
  const deps = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(501), laneRun(502, { fork: true })] },
    jobs: {
      501: [
        laneJob(9001),
        laneJob(9002, { conclusion: "skipped" }),
        laneJob(9003, { conclusion: "success", name: "report" }),
      ],
    },
    annotations: {
      9001: [
        annotation(laneRecord({ runId: 501, runAttempt: 1 })),
        { message: "Node 20 is deprecated" },
      ],
      9003: [annotation(laneRecord({ runId: 777 })), annotation({ v: 2, lane: "x" })],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.ok(!deps.calls.some((c) => c.includes("runs/502/")), "a fork run is not read");
  assert.ok(!deps.calls.some((c) => c.includes("check-runs/9002/")), "a skipped job is not read");
  const outcomes = readOutcomes(sink);
  assert.equal(outcomes.length, 1);
  assert.deepEqual(
    {
      run: outcomes[0].run_id,
      attempt: outcomes[0].run_attempt,
      trace: outcomes[0].trace_id,
      check: outcomes[0].check_run_id,
      lane: outcomes[0].lane,
      cls: outcomes[0].record.class,
    },
    {
      run: 501,
      attempt: 1,
      trace: traceIdOf(501, 1),
      check: 9001,
      lane: "upstream-apply-changelog",
      cls: "max-turns",
    },
  );
  assert.ok(
    !readFileSync(paths(sink).outcomes, "utf8").includes(MARKER),
    "no annotation free text is stored",
  );
  assert.match(result.out, /"mismatched":1/);
  const [row] = readRows(sink);
  assert.deepEqual(
    { cls: row.failure_class, source: row.failure_class_source, trace: row.trace_id },
    { cls: "max-turns", source: "lane-outcome", trace: traceIdOf(501, 1) },
  );
  assert.deepEqual(
    query(readRows(sink), { class: "max-turns" }).map((r) => r.artifact_id),
    [1],
  );
  assert.deepEqual(
    query(readRows(sink), { trace: traceIdOf(501, 1) }).map((r) => r.artifact_id),
    [1],
  );

  const again = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(501)] },
    jobs: { 501: [laneJob(9001)] },
    annotations: {},
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: again }).code, 0);
  assert.ok(
    !again.calls.some((c) => c.includes("check-runs/9001/")),
    "a job already held is not read again",
  );
  assert.equal(readOutcomes(sink).length, 1);
});

const PIPELINE_TRACE = "bb5f084e7956f587fb28b3778de3dfe8";
const REVIEW_RUN = 49684485582;
const REVIEW_RECORD = {
  v: 1,
  lane: "code-review",
  outcome: "success",
  credential: { secret: "CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" },
  maxTurns: 25,
  runId: REVIEW_RUN,
  runAttempt: 1,
  traceId: PIPELINE_TRACE,
  spanId: "a0189a0594d895e9",
  parentSpanId: "b6304f2d7b0aa8a1",
};
const pullReview = (record) => {
  const sink = sinkDir();
  const deps = outcomeDeps({
    runs: {
      "on-pull-request-review.yml": [
        laneRun(REVIEW_RUN, { path: ".github/workflows/on-pull-request-review.yml" }),
      ],
    },
    jobs: {
      [REVIEW_RUN]: [
        laneJob(153042562291, {
          conclusion: "success",
          name: "Run Agent",
          steps: [{ name: "Report stage outcome", conclusion: "success" }],
        }),
      ],
    },
    annotations: {
      153042562291: [
        {
          annotation_level: "notice",
          message: `code-review completed. lane-outcome ${JSON.stringify(record)} Findings (if any) are in the PR comments.`,
        },
      ],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  return {
    outcomes: readOutcomes(sink),
    mismatched: Number(/"mismatched":(\d+)/.exec(result.out)[1]),
  };
};

test("a record that names its run attempt is kept when it carries its pipeline's trace id, and its row keeps the run attempt's", () => {
  const { outcomes, mismatched } = pullReview(REVIEW_RECORD);
  assert.equal(mismatched, 0);
  assert.deepEqual(
    outcomes.map((o) => ({
      run: o.run_id,
      attempt: o.run_attempt,
      lane: o.lane,
      rowTrace: o.trace_id,
      recordTrace: o.record.traceId,
    })),
    [
      {
        run: REVIEW_RUN,
        attempt: 1,
        lane: "on-pull-request-review",
        rowTrace: traceIdOf(REVIEW_RUN, 1),
        recordTrace: PIPELINE_TRACE,
      },
    ],
  );
});

test("a record that names another run or attempt, or names no whole run attempt and carries another trace id, is still dropped", () => {
  const { runId, runAttempt, ...unnamed } = REVIEW_RECORD;
  for (const record of [
    { ...REVIEW_RECORD, runId: runId + 1 },
    { ...REVIEW_RECORD, runAttempt: runAttempt + 1 },
    unnamed,
    { ...unnamed, runId },
    { ...unnamed, runAttempt },
  ]) {
    const { outcomes, mismatched } = pullReview(record);
    assert.deepEqual(
      { kept: outcomes.length, mismatched },
      { kept: 0, mismatched: 1 },
      JSON.stringify(record),
    );
  }
  assert.equal(
    pullReview({ ...unnamed, traceId: traceIdOf(runId, runAttempt) }).outcomes.length,
    1,
  );
});

test("a job an interrupted pull left half written is read again whole, so its records can still disagree", () => {
  const sink = sinkWithRows([metricsRow(1, 501, "apply-changelog")]);
  const first = laneRecord({ class: "rate-limit" });
  const half = {
    run_id: 501,
    run_attempt: 1,
    trace_id: traceIdOf(501, 1),
    check_run_id: 9001,
    job_name: "apply-changelog",
    lane: "upstream-apply-changelog",
    workflow: "upstream-apply-changelog",
    created_at: iso(NOW - 3600_000),
    date: "2026-11-02",
    record: first,
    job_records: 2,
  };
  writeFileSync(paths(sink).outcomes, `${JSON.stringify(half)}\n`);
  const deps = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(501)] },
    jobs: { 501: [laneJob(9001)] },
    annotations: { 9001: [annotation(first), annotation(laneRecord({ class: "overloaded" }))] },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(
    readOutcomes(sink).map((o) => [o.record.class, o.job_records]),
    [
      ["rate-limit", 2],
      ["overloaded", 2],
    ],
  );
  const [row] = readRows(sink);
  assert.deepEqual([row.failure_class, row.failure_class_source], [null, "disagree"]);
});

test("a row's failure class stays null when its run attempt's records disagree, and differs per attempt", () => {
  const sink = sinkWithRows(
    [1, 2].map((attempt) => metricsRow(attempt, 601, "review", { attempt })),
  );
  const deps = outcomeDeps({
    runs: { "on-issue-triage.yml": [laneRun(601, { attempt: 2 })] },
    jobs: {
      601: [
        laneJob(1, { attempt: 1 }),
        laneJob(2, { attempt: 1, name: "review-2" }),
        laneJob(3, { attempt: 2 }),
      ],
    },
    annotations: {
      1: [annotation(laneRecord({ class: "rate-limit", handoff: true }))],
      2: [annotation(laneRecord({ outcome: "success", class: undefined }))],
      3: [annotation(laneRecord({ class: "overloaded" }))],
    },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(
    readRows(sink).map((r) => [r.failure_class, r.failure_class_source]),
    [
      [null, "disagree"],
      ["overloaded", "lane-outcome"],
    ],
  );
});

const pullTwoLegs = (jobIds, records) => {
  const sink = sinkWithRows(jobIds.map((jobId, i) => metricsRow(i + 1, 801, jobId)));
  const deps = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(801)] },
    jobs: { 801: records.map((_, i) => laneJob(i + 1, { name: `leg-${i + 1}` })) },
    annotations: Object.fromEntries(
      records.map((record, i) => [i + 1, [annotation(laneRecord(record))]]),
    ),
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  return readRows(sink).map((r) => [r.job_id, r.failure_class, r.failure_class_source]);
};

test("in an attempt with one failed and one successful job, each row takes its own job's record by jobId", () => {
  const rows = pullTwoLegs(
    ["apply-changelog", "verify-env-scrub"],
    [
      { jobId: "apply-changelog", class: "rate-limit" },
      { jobId: "verify-env-scrub", outcome: "success", class: undefined },
    ],
  );
  assert.deepEqual(rows, [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["verify-env-scrub", null, "lane-outcome"],
  ]);
});

test("two jobs failing with different classes each keep their own class by jobId", () => {
  const rows = pullTwoLegs(
    ["apply-changelog", "verify-env-scrub"],
    [
      { jobId: "apply-changelog", class: "rate-limit" },
      { jobId: "verify-env-scrub", class: "overloaded" },
    ],
  );
  assert.deepEqual(rows, [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["verify-env-scrub", "overloaded", "lane-outcome"],
  ]);
});

test("two ci-workflows agent legs of one review attempt, one failed and one passed, each take their own class by the <stage>-<leg-id> jobId their records carry", () => {
  const legs = ["code-review-p01-primary", "security-review-p01-primary"];
  const sink = sinkWithRows(legs.map((jobId, i) => metricsRow(i + 1, 803, jobId)));
  const agentRecord = (jobId, fields) =>
    laneRecord({
      lane: jobId.replace(/-p01-primary$/, ""),
      jobId,
      runId: 803,
      runAttempt: 1,
      traceId: "c".repeat(32),
      parentSpanId: "d".repeat(16),
      ...fields,
    });
  const deps = outcomeDeps({
    runs: {
      "on-pull-request-review.yml": [
        laneRun(803, { path: ".github/workflows/on-pull-request-review.yml" }),
      ],
    },
    jobs: {
      803: legs.map((jobId, i) =>
        laneJob(i + 1, {
          name: `review / ${jobId}`,
          steps: [{ name: "Report stage outcome", conclusion: "success" }],
        }),
      ),
    },
    annotations: {
      1: [annotation(agentRecord(legs[0], { class: "rate-limit" }))],
      2: [annotation(agentRecord(legs[1], { outcome: "success", class: undefined }))],
    },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(
    readRows(sink).map((r) => [r.job_id, r.failure_class, r.failure_class_source]),
    [
      ["code-review-p01-primary", "rate-limit", "lane-outcome"],
      ["security-review-p01-primary", null, "lane-outcome"],
    ],
  );
});

test("records with no jobId set every row of the attempt as before, and a row no jobId matches falls back to them alone", () => {
  assert.deepEqual(
    pullTwoLegs(
      ["apply-changelog", "verify-env-scrub"],
      [{ class: "rate-limit" }, { outcome: "success", class: undefined }],
    ),
    [
      ["apply-changelog", null, "disagree"],
      ["verify-env-scrub", null, "disagree"],
    ],
  );
  assert.deepEqual(
    pullTwoLegs(
      ["apply-changelog", "verify-env-scrub"],
      [{ class: "rate-limit" }, { class: "rate-limit" }],
    ),
    [
      ["apply-changelog", "rate-limit", "lane-outcome"],
      ["verify-env-scrub", "rate-limit", "lane-outcome"],
    ],
  );
  assert.deepEqual(
    pullTwoLegs(
      ["apply-changelog", "verify-env-scrub", "report"],
      [
        { jobId: "apply-changelog", class: "rate-limit" },
        { jobId: "elsewhere", class: "auth" },
        { class: "overloaded" },
      ],
    ),
    [
      ["apply-changelog", "rate-limit", "lane-outcome"],
      ["verify-env-scrub", "overloaded", "lane-outcome"],
      ["report", "overloaded", "lane-outcome"],
    ],
  );
  assert.deepEqual(
    pullTwoLegs(["apply-changelog", "report"], [{ jobId: "apply-changelog", class: "rate-limit" }]),
    [
      ["apply-changelog", "rate-limit", "lane-outcome"],
      ["report", null, "none"],
    ],
  );
});

test("pull-outcomes lists each lane workflow's recent runs and then its backlog, stops at its own budget without touching the transcript pull's state, and drains the backlog from the workflow with the oldest cursor", () => {
  const sink = sinkDir();
  const transcriptState = {
    last_success_at: iso(NOW - 3600_000),
    resume_cutoff_at: null,
    gh_calls: 12,
  };
  seedState(sink, transcriptState);
  const full = outcomeDeps();
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: full }).code, 0);
  assert.deepEqual(
    full.calls.map((c) => /workflows\/([^/]+)\/runs/.exec(c)?.[1]),
    [...LANE_WORKFLOWS, ...LANE_WORKFLOWS],
  );
  const stopped = { ...outcomeDeps(), now: () => NOW + 3600_000, outcomeCallBudget: 3 };
  const result = run(["pull-outcomes", "--sink", sink], { deps: stopped });
  assert.equal(result.code, 0, result.err);
  assert.match(result.out, /gh calls: 3 of 3/);
  const state = stateOf(sink);
  assert.deepEqual(
    {
      last_success_at: state.last_success_at,
      resume_cutoff_at: state.resume_cutoff_at,
      gh_calls: state.gh_calls,
    },
    transcriptState,
  );
  assert.equal(state.outcomes.budget_exhausted, true);
  assert.deepEqual(
    LANE_WORKFLOWS.slice(2, 4).map((w) => state.outcomes.cursors[w]),
    [stamp(NOW - 5 * 3600_000), stamp(NOW - 6 * 3600_000)],
  );
  const resumed = { ...outcomeDeps(), now: () => NOW + 2 * 3600_000 };
  run(["pull-outcomes", "--sink", sink], { deps: resumed });
  assert.equal(
    /workflows\/([^/]+)\/runs/.exec(resumed.calls[LANE_WORKFLOWS.length])[1],
    LANE_WORKFLOWS[3],
  );
  assert.equal(stateOf(sink).outcomes.budget_exhausted, false);
});

test("every workflow whose runs write lane-outcome records is in LANE_WORKFLOWS, and nothing else", () => {
  const files = new Map(workflowLines());
  const direct =
    /^\s+(- )?uses:\s*melodic-software\/ci-workflows\/\.github\/(actions\/(publish-stage-telemetry|run-automation-core)|workflows\/(ad-hoc-agent|explore|implement-work-item|research|review-pull-request|run-agent-stage|run-mutation-tests|scan-architecture|simplify-code|tidy-code|triage-work-item|unblock-pull-request)\.yml)@/;
  const local = (lines) =>
    lines
      .map((l) => /^\s+(- )?uses:\s*(?:\.|\$)\/\.github\/workflows\/([^\s@]+\.yml)/.exec(l)?.[2])
      .filter(Boolean);
  const lane = new Set(
    [...files].filter(([, lines]) => lines.some((l) => direct.test(l))).map(([file]) => file),
  );
  for (let grew = true; grew; ) {
    grew = false;
    for (const [file, lines] of files)
      if (!lane.has(file) && local(lines).some((called) => lane.has(called))) grew = lane.add(file);
  }
  const callOnly = (lines) => {
    const at = lines.findIndex((l) => /^on:/.test(l));
    const triggers = lines
      .slice(at + 1)
      .filter(
        (l, i, rest) => rest.slice(0, i).every((p) => !/^\S/.test(p)) && /^ {2}[a-z_]+:/.test(l),
      );
    return triggers.length === 1 && /workflow_call/.test(triggers[0]);
  };
  const expected = [...lane]
    .filter((file) => !callOnly(files.get(file)))
    .sort((a, b) => a.localeCompare(b));
  assert.ok(
    expected.includes("on-pull-request-review.yml") &&
      !expected.includes("pr-run-activity-read.yml"),
    "a lane caller is in, a reusable is out",
  );
  assert.deepEqual(
    [...LANE_WORKFLOWS].sort((a, b) => a.localeCompare(b)),
    expected,
  );
});

test("a pull-outcomes pass after a budget stop skips each run attempt it already read, though its jobs held no record", () => {
  const sink = sinkDir();
  const backlog = {
    runs: { [LANE_WORKFLOWS[0]]: [laneRun(701), laneRun(702)] },
    jobs: { 701: [laneJob(71, { conclusion: "success", name: "gate" })], 702: [laneJob(72)] },
    annotations: { 72: [annotation(laneRecord({}))] },
  };
  const first = { ...outcomeDeps(backlog), outcomeCallBudget: 4 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(
    [
      ...new Set(
        first.calls.filter((c) => c.includes("/runs/7")).map((c) => /runs\/(\d+)/.exec(c)[1]),
      ),
    ],
    ["701"],
  );
  const shown = JSON.parse(run(["status", "--sink", sink], { deps: fakeDeps([]) }).out);
  assert.deepEqual(
    { exhausted: shown.outcomes_budget_exhausted, resume: shown.outcomes_resume_cutoff_at },
    { exhausted: true, resume: new Date(NOW - 30 * 86400_000).toISOString() },
  );
  const second = outcomeDeps(backlog);
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.ok(
    !second.calls.some((c) => c.includes("runs/701/") || c.includes("check-runs/71/")),
    "the run read before the stop costs no call",
  );
  assert.deepEqual(
    readOutcomes(sink).map((o) => o.check_run_id),
    [72],
  );
});

const jobReads = (deps) =>
  deps.calls
    .map((c) => /actions\/runs\/(\d+)\/jobs/.exec(c)?.[1])
    .filter(Boolean)
    .map(Number);

test("pull-outcomes reads every run of a workflow that ran more than the 1,000 a filtered listing returns, oldest first", () => {
  const sink = sinkDir();
  const runs = Array.from({ length: 1500 }, (_, i) =>
    laneRun(10_000 + i, { created: NOW - 20 * DAYS + i * 15 * 60_000 }),
  );
  const deps = { ...outcomeDeps({ runs: { [LANE_WORKFLOWS[0]]: runs } }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(
    jobReads(deps),
    runs.map((r) => r.id),
  );
});

test("pull-outcomes reads every run of a burst of more than 1,000 runs within one minute that starts at its cursor", () => {
  const sink = sinkDir();
  const start = NOW - 20 * DAYS;
  const outcomes = caughtUp(LANE_WORKFLOWS[0]);
  seedState(sink, {
    outcomes: { ...outcomes, cursors: { ...outcomes.cursors, [LANE_WORKFLOWS[0]]: iso(start) } },
  });
  const runs = Array.from({ length: 1001 }, (_, i) =>
    laneRun(20_000 + i, { created: start + Math.floor((i * 59) / 1001) * 1000 }),
  );
  const deps = { ...outcomeDeps({ runs: { [LANE_WORKFLOWS[0]]: runs } }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(
    jobReads(deps),
    runs.map((r) => r.id),
  );
});

test("a budget-stopped pull-outcomes pass leaves the workflow's cursor at its oldest unread run, which status reports and the next pass lists from", () => {
  const sink = sinkDir();
  seedState(sink, { outcomes: caughtUp(LANE_WORKFLOWS[0]) });
  const backlog = {
    runs: {
      [LANE_WORKFLOWS[0]]: [
        laneRun(801, { created: NOW - 20 * DAYS }),
        laneRun(802, { created: NOW - 10 * DAYS }),
        laneRun(803, { created: NOW - 5 * DAYS }),
      ],
    },
  };
  const first = { ...outcomeDeps(backlog), outcomeCallBudget: LANE_WORKFLOWS.length + 3 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(jobReads(first), [801]);
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 10 * DAYS));
  assert.equal(
    JSON.parse(run(["status", "--sink", sink], { deps: fakeDeps([]) }).out)
      .outcomes_resume_cutoff_at,
    stamp(NOW - 10 * DAYS),
  );
  const second = outcomeDeps(backlog);
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.ok(
    second.calls[LANE_WORKFLOWS.length].includes(
      `created=${encodeURIComponent(stamp(NOW - 10 * DAYS))}`,
    ),
    second.calls[LANE_WORKFLOWS.length],
  );
  assert.deepEqual(jobReads(second), [802, 803]);
  assert.equal(stateOf(sink).outcomes.resume_cutoff_at, null);
});

test("pull-outcomes reads no job of a first-attempt run whose every job was skipped", () => {
  const sink = sinkDir();
  const deps = outcomeDeps({
    runs: {
      [LANE_WORKFLOWS[0]]: [
        laneRun(901, { conclusion: "skipped" }),
        laneRun(902, { conclusion: "skipped", attempt: 2 }),
        laneRun(903),
      ],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(
    jobReads(deps).sort((a, b) => a - b),
    [902, 903],
  );
  assert.match(result.out, /"skipped_runs":1/);
});

test("a run whose read failed holds its workflow's cursor, and the next pass reads only that run again", () => {
  const sink = sinkDir();
  seedState(sink, { outcomes: caughtUp(LANE_WORKFLOWS[0]) });
  const runs = {
    [LANE_WORKFLOWS[0]]: [
      laneRun(951, { created: NOW - 20 * DAYS }),
      laneRun(952, { created: NOW - 10 * DAYS }),
    ],
  };
  const first = outcomeDeps({ runs, failing: [951] });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 20 * DAYS));
  assert.match(stateOf(sink).outcomes.last_error, /^fetch-failed: 1 run/);
  const second = outcomeDeps({ runs });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [951]);
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 6 * 3600_000));
});

test("a failed run read followed by more than 1,000 runs holds the cursor while the pass reads every later run", () => {
  const sink = sinkDir();
  seedState(sink, { outcomes: caughtUp(LANE_WORKFLOWS[0]) });
  const later = Array.from({ length: 1200 }, (_, i) =>
    laneRun(30_001 + i, { created: NOW - 19 * DAYS + i * 10 * 60_000 }),
  );
  const runs = { [LANE_WORKFLOWS[0]]: [laneRun(30_000, { created: NOW - 20 * DAYS }), ...later] };
  const first = { ...outcomeDeps({ runs, failing: [30_000] }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(new Set(jobReads(first)), new Set(later.map((r) => r.id)));
  assert.ok(
    first.calls.some((c) => c.includes("runs/30000/artifacts")),
    "failed run 30000 failed on artifacts read before jobs",
  );
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 20 * DAYS));
  const second = { ...outcomeDeps({ runs }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [30_000]);
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 6 * 3600_000));
});

const annotationReads = (deps) =>
  deps.calls
    .map((c) => /check-runs\/(\d+)\/annotations/.exec(c)?.[1])
    .filter(Boolean)
    .map(Number);

const capturedJobs = JSON.parse(
  readFileSync(path.join(import.meta.dirname, "pull-outcomes-jobs.fixture.json"), "utf8"),
);
const jobsOf = (runId) =>
  Object.entries(capturedJobs).find(([query]) => query.startsWith(`actions/runs/${runId}/jobs?`))[1]
    .jobs;

test("pull-outcomes reads the annotations of a captured job that ran a lane step, under any name a lane step has had, or whose steps are not listed, and of no other job", () => {
  const sink = sinkDir();
  const pipeline = jobsOf(49166786255);
  const changelog = jobsOf(49040255955);
  const work = jobsOf(49211623000);
  const legs = pipeline.filter((job) =>
    job.steps.some((step) => step.name === "Report lane outcome" && step.conclusion === "success"),
  );
  assert.deepEqual(
    legs.map((job) => job.id),
    [151248328729, 151248332572],
  );
  assert.ok(
    changelog.some(
      (job) =>
        job.conclusion === "success" &&
        job.steps.some(
          (step) => step.name === "Report the skipped key leg" && step.conclusion === "skipped",
        ),
    ),
    "the gate job skipped its lane step",
  );
  assert.ok(
    work.some((job) =>
      job.steps.some((step) => step.name === "Report API budget" && step.conclusion === "success"),
    ),
    "the gate job ran a report step that writes no record",
  );
  assert.ok(
    [...pipeline, ...changelog, ...work]
      .filter((job) => job.conclusion === "skipped")
      .every((job) => job.steps.length === 0),
    "a skipped job lists no steps",
  );
  const renamed = [
    "Record the subscription leg",
    "Report stage outcome",
    "Report chunk 1's outcome",
  ].map((name, i) => ({
    ...legs[0],
    id: i + 1,
    steps: legs[0].steps.map((step) =>
      step.name === "Report lane outcome" ? { ...step, name } : step,
    ),
  }));
  const { steps: _unlisted, ...unlisted } = { ...legs[1], id: 4 };
  const deps = outcomeDeps({
    runs: {
      [LANE_WORKFLOWS[0]]: [
        laneRun(49166786255, { created: NOW - 4 * 3600_000 }),
        laneRun(49040255955, { created: NOW - 3 * 3600_000 }),
        laneRun(49211623000, { created: NOW - 2 * 3600_000 }),
        laneRun(1101),
      ],
    },
    jobs: {
      49166786255: pipeline,
      49040255955: changelog,
      49211623000: work,
      1101: [...renamed, unlisted],
    },
    annotations: { 151248328729: [annotation(laneRecord({}))] },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(annotationReads(deps), [151248328729, 151248332572, 1, 2, 3, 4]);
  assert.match(result.out, /"laneless_jobs":10/);
  assert.deepEqual(
    readOutcomes(sink).map((o) => o.check_run_id),
    [151248328729],
  );
});

test("every workflow step that writes lane-outcome records has a LANE_STEP name", () => {
  const names = new Set(["Report lane outcome", "Report stage outcome"]);
  for (const [file, lines] of workflowLines()) {
    lines.forEach((line, i) => {
      if (
        !/^\s+(- )?uses:\s*\S*\/\.github\/actions\/(publish-stage-telemetry|report-lane-otel)\b/.test(
          line,
        )
      )
        return;
      const head = lines.slice(0, i + 1).findLast((l) => /^\s+- /.test(l));
      const name = /^\s+- name:\s*(.+?)\s*$/.exec(head)?.[1];
      assert.ok(name, `${file}:${i + 1} names its step`);
      names.add(name);
    });
  }
  assert.ok(names.has("Record the leg") && names.size > 3, "the local steps are found");
  assert.deepEqual(
    [...names].filter((name) => !LANE_STEP.test(name)),
    [],
  );
});

test("pull-outcomes reads the runs since its last pass before the backlog, and drains the backlog with what is left of its budget", () => {
  const sink = sinkDir();
  const workflow = LANE_WORKFLOWS[0];
  const others = Object.fromEntries(
    LANE_WORKFLOWS.filter((w) => w !== workflow).map((w) => [w, iso(NOW - 6 * 3600_000)]),
  );
  seedState(sink, {
    outcomes: {
      last_attempt_at: iso(NOW - 6 * 3600_000),
      resume_cutoff_at: iso(NOW - 20 * DAYS),
      cursors: { ...others, [workflow]: iso(NOW - 20 * DAYS) },
    },
  });
  const runs = {
    runs: {
      [workflow]: [
        laneRun(1201, { created: NOW - 20 * DAYS }),
        laneRun(1202, { created: NOW - 10 * DAYS }),
        laneRun(1203, { created: NOW - 2 * 3600_000 }),
      ],
    },
  };
  const first = { ...outcomeDeps(runs), outcomeCallBudget: LANE_WORKFLOWS.length + 2 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(jobReads(first), [1203]);
  let own = stateOf(sink).outcomes;
  assert.deepEqual(
    [own.budget_exhausted, own.cursors[workflow], own.resume_cutoff_at],
    [true, stamp(NOW - 20 * DAYS), stamp(NOW - 20 * DAYS)],
  );
  const second = outcomeDeps(runs);
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [1201, 1202]);
  own = stateOf(sink).outcomes;
  assert.deepEqual(
    [own.budget_exhausted, own.cursors[workflow], own.resume_cutoff_at],
    [false, stamp(NOW - 6 * 3600_000), null],
  );
});

test("a recent read the budget cut short joins the next pass's backlog, so the next pass still reads the newest runs first", () => {
  const sink = sinkDir();
  const workflow = LANE_WORKFLOWS[0];
  const lastPass = iso(NOW - 3 * DAYS - 6 * 3600_000);
  seedState(sink, {
    outcomes: {
      last_attempt_at: iso(NOW - 3 * DAYS),
      cursors: Object.fromEntries(LANE_WORKFLOWS.map((w) => [w, lastPass])),
    },
  });
  const runs = {
    runs: {
      [workflow]: [
        laneRun(1301, { created: NOW - 3 * DAYS }),
        laneRun(1302, { created: NOW - 2 * DAYS }),
        laneRun(1303, { created: NOW - 3600_000 }),
      ],
    },
  };
  const first = { ...outcomeDeps(runs), outcomeCallBudget: 3 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(jobReads(first), [1301]);
  assert.equal(stateOf(sink).outcomes.cursors[workflow], stamp(NOW - 2 * DAYS));
  const second = {
    ...outcomeDeps(runs),
    now: () => NOW + DAYS,
    outcomeCallBudget: LANE_WORKFLOWS.length + 2,
  };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [1303]);
  const third = { ...outcomeDeps(runs), now: () => NOW + DAYS };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: third }).code, 0);
  assert.deepEqual(jobReads(third), [1302]);
});

test("a first pull-outcomes pass reads the last 6 hours before the 30-day backlog", () => {
  const sink = sinkDir();
  const runs = {
    runs: {
      [LANE_WORKFLOWS[0]]: [
        laneRun(1401, { created: NOW - 20 * DAYS }),
        laneRun(1402, { created: NOW - 2 * 3600_000 }),
      ],
    },
  };
  const deps = { ...outcomeDeps(runs), outcomeCallBudget: LANE_WORKFLOWS.length + 2 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(jobReads(deps), [1402]);
  assert.equal(stateOf(sink).outcomes.resume_cutoff_at, stamp(NOW - 30 * DAYS));
});
