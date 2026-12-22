// test-scope: .github/workflows/*.yml
// test-scope: scripts/lane-transcripts/*
// test-scope: scripts/fixtures/ci-automation-verdict/otel-review-dispatch-telemetry.jsonl
import assert from "node:assert/strict";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { LANE_STEP, LANE_WORKFLOWS } from "./pull.mjs";
import { fakeDeps, iso, MARKER, NOW, REPO_ID, run, seedState, sinkDir, stateOf, workflowLines } from "./pull-fixtures.mjs";
import { paths, query, readOutcomes, readRows, traceIdOf, writeRows } from "./store.mjs";
process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const annotation = (record) => ({ annotation_level: "notice", message: `Lane stopped. lane-outcome ${JSON.stringify(record)} Last SDK result: ${MARKER}` });
const laneRecord = (fields) => ({ v: 1, lane: "upstream-apply-changelog", outcome: "failure", class: "max-turns", credential: { secret: "CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" }, ...fields });
const laneRun = (id, { attempt = 1, fork = false, path: workflowPath = ".github/workflows/upstream-apply-changelog.yml", created = NOW - 3600_000, conclusion = "success" } = {}) => ({ id, run_attempt: attempt, name: "upstream-apply-changelog", path: workflowPath, conclusion, repository: { id: REPO_ID }, head_repository: { id: fork ? 1 : REPO_ID }, created_at: iso(created) });
const laneJob = (id, { attempt = 1, conclusion = "failure", name = "apply-changelog", steps = [{ name: "Record the leg", conclusion: "success" }] } = {}) => ({ id, run_attempt: attempt, name, conclusion, completed_at: iso(NOW - 3600_000), steps });

const stamp = (ms) => new Date(ms).toISOString();

/**
 * GitHub's filtered run listing, as `pull-outcomes-listing.fixture.json`
 * captured it: newest first, `created=FROM..TO` inclusive at both ends, and
 * an empty page with `total_count` 0 past the 1,000th run.
 */
function listedPage(runs, created, page, perPage = 100) {
  const [from, to] = decodeURIComponent(created).split("..").map(Date.parse);
  const matched = runs.filter((r) => Date.parse(r.created_at) >= from && Date.parse(r.created_at) <= to).sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));
  if (page * perPage > 1000) return { total_count: 0, workflow_runs: [] };
  return { total_count: matched.length, workflow_runs: matched.slice((page - 1) * perPage, page * perPage) };
}

test("the run-listing fake answers each captured GitHub filtered listing as GitHub did", () => {
  const captured = JSON.parse(readFileSync(path.join(import.meta.dirname, "pull-outcomes-listing.fixture.json"), "utf8"));
  const answerTo = (pattern) => Object.entries(captured).find(([query]) => pattern.test(query))[1];
  assert.ok(answerTo(/created=2026-10-15[^&]*&status=completed&per_page=3&page=1$/).total_count > 1000, "page 1 reports the span's full count past the 1,000-run cap");
  assert.deepEqual(answerTo(/per_page=100&page=11$/), { total_count: 0, workflow_runs: [] }, "a page past the 1,000th run reports no count and no runs");
  const seen = [...new Map(Object.values(captured).flatMap((answer) => answer.workflow_runs.map((r) => [r.id, r]))).values()];
  for (const [query, answer] of Object.entries(captured)) {
    const m = /created=([^&]+)&status=completed&per_page=(\d+)&page=(\d+)$/.exec(query);
    const fake = listedPage(seen, encodeURIComponent(m[1]), Number(m[3]), Number(m[2]));
    assert.deepEqual(fake.workflow_runs, answer.workflow_runs, query);
    assert.equal(fake.total_count, Math.min(answer.total_count, seen.length), query);
    for (const run of answer.workflow_runs) assert.deepEqual(new Set(Object.keys(laneRun(run.id))), new Set(Object.keys(run)), query);
  }
});

function pageOneOnly(map, id, page) {
  return page === "1" ? (map[id] ?? []) : [];
}

function outcomeGhResponse(url, { runs, artifacts, artifactBytes, jobs, annotations, failing }) {
  let m = /actions\/workflows\/([^/]+)\/runs\?created=([^&]+)&status=completed&per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify(listedPage(runs[m[1]] ?? [], m[2], Number(m[3]))));
  if (failing.some((id) => url.includes(`runs/${id}/`) || url.includes(`artifacts/${id}/`))) {
    throw Object.assign(new Error("HTTP 502"), { status: 1 });
  }
  m = /actions\/runs\/(\d+)\/artifacts\?per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify({ artifacts: pageOneOnly(artifacts, m[1], m[2]) }));
  m = /actions\/artifacts\/(\d+)\/zip$/.exec(url);
  if (m) {
    const payload = artifactBytes[m[1]];
    if (payload === undefined) throw Object.assign(new Error("HTTP 404"), { status: 1 });
    return Buffer.isBuffer(payload) ? payload : Buffer.from(payload);
  }
  m = /actions\/runs\/(\d+)\/jobs\?filter=all&per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify({ jobs: pageOneOnly(jobs, m[1], m[2]) }));
  m = /check-runs\/(\d+)\/annotations\?per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify(pageOneOnly(annotations, m[1], m[2])));
  throw Object.assign(new Error("unexpected gh call"), { status: 9 });
}

function fakeZipOf(entries) {
  return Buffer.from(JSON.stringify(entries));
}

function outcomeDeps({ runs = {}, artifacts = {}, artifactBytes = {}, jobs = {}, annotations = {}, failing = [] } = {}) {
  const calls = [];
  return {
    calls,
    now: () => NOW,
    sleep: () => {},
    gh(args) {
      calls.push(args[1]);
      return outcomeGhResponse(args[1], { runs, artifacts, artifactBytes, jobs, annotations, failing });
    },
    unzip(args) {
      const entries = JSON.parse(readFileSync(args[1], "utf8"));
      if (args[0] === "-Z1") return Buffer.from(`${Object.keys(entries).join("\n")}\n`);
      if (args[0] === "-p") return Buffer.from(entries[args[2]]);
      throw new Error(`unexpected unzip args: ${args.join(" ")}`);
    },
  };
}

test("pull-outcomes copies each validated record from a lane run's job annotations, skipping forks, skipped jobs and records naming another run, and sets the row's failure class", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  writeRows(sink, [{ artifact_id: 1, run_id: 501, run_attempt: 1, job_id: "apply-changelog", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null }]);
  const deps = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(501), laneRun(502, { fork: true })] },
    jobs: { 501: [laneJob(9001), laneJob(9002, { conclusion: "skipped" }), laneJob(9003, { conclusion: "success", name: "report" })] },
    annotations: {
      9001: [annotation(laneRecord({ runId: 501, runAttempt: 1 })), { message: "Node 20 is deprecated" }],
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
    { run: outcomes[0].run_id, attempt: outcomes[0].run_attempt, trace: outcomes[0].trace_id, check: outcomes[0].check_run_id, lane: outcomes[0].lane, cls: outcomes[0].record.class },
    { run: 501, attempt: 1, trace: traceIdOf(501, 1), check: 9001, lane: "upstream-apply-changelog", cls: "max-turns" },
  );
  assert.ok(!readFileSync(paths(sink).outcomes, "utf8").includes(MARKER), "no annotation free text is stored");
  assert.match(result.out, /"mismatched":1/);
  const [row] = readRows(sink);
  assert.deepEqual({ cls: row.failure_class, source: row.failure_class_source, trace: row.trace_id }, { cls: "max-turns", source: "lane-outcome", trace: traceIdOf(501, 1) });
  assert.deepEqual(query(readRows(sink), { class: "max-turns" }).map((r) => r.artifact_id), [1]);
  assert.deepEqual(query(readRows(sink), { trace: traceIdOf(501, 1) }).map((r) => r.artifact_id), [1]);

  const again = outcomeDeps({ runs: { "upstream-apply-changelog.yml": [laneRun(501)] }, jobs: { 501: [laneJob(9001)] }, annotations: {} });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: again }).code, 0);
  assert.ok(!again.calls.some((c) => c.includes("check-runs/9001/")), "a job already held is not read again");
  assert.equal(readOutcomes(sink).length, 1);
});

const PIPELINE_TRACE = "bb5f084e7956f587fb28b3778de3dfe8";
const REVIEW_RUN = 49684485582;
const REVIEW_RECORD = { v: 1, lane: "code-review", outcome: "success", credential: { secret: "CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" }, maxTurns: 25, runId: REVIEW_RUN, runAttempt: 1, traceId: PIPELINE_TRACE, spanId: "a0189a0594d895e9", parentSpanId: "b6304f2d7b0aa8a1" };
const pullReview = (record) => {
  const sink = sinkDir();
  const deps = outcomeDeps({
    runs: { "on-pull-request-review.yml": [laneRun(REVIEW_RUN, { path: ".github/workflows/on-pull-request-review.yml" })] },
    jobs: { [REVIEW_RUN]: [laneJob(153042562291, { conclusion: "success", name: "Run Agent", steps: [{ name: "Report stage outcome", conclusion: "success" }] })] },
    annotations: { 153042562291: [{ annotation_level: "notice", message: `code-review completed. lane-outcome ${JSON.stringify(record)} Findings (if any) are in the PR comments.` }] },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  return { outcomes: readOutcomes(sink), mismatched: Number(/"mismatched":(\d+)/.exec(result.out)[1]) };
};

test("a record that names its run attempt is kept when it carries its pipeline's trace id, and its row keeps the run attempt's", () => {
  const { outcomes, mismatched } = pullReview(REVIEW_RECORD);
  assert.equal(mismatched, 0);
  assert.deepEqual(
    outcomes.map((o) => ({ run: o.run_id, attempt: o.run_attempt, lane: o.lane, rowTrace: o.trace_id, recordTrace: o.record.traceId })),
    [{ run: REVIEW_RUN, attempt: 1, lane: "on-pull-request-review", rowTrace: traceIdOf(REVIEW_RUN, 1), recordTrace: PIPELINE_TRACE }],
  );
});

test("a record that names another run or attempt, or names no whole run attempt and carries another trace id, is still dropped", () => {
  const { runId, runAttempt, ...unnamed } = REVIEW_RECORD;
  for (const record of [{ ...REVIEW_RECORD, runId: runId + 1 }, { ...REVIEW_RECORD, runAttempt: runAttempt + 1 }, unnamed, { ...unnamed, runId }, { ...unnamed, runAttempt }]) {
    const { outcomes, mismatched } = pullReview(record);
    assert.deepEqual({ kept: outcomes.length, mismatched }, { kept: 0, mismatched: 1 }, JSON.stringify(record));
  }
  assert.equal(pullReview({ ...unnamed, traceId: traceIdOf(runId, runAttempt) }).outcomes.length, 1);
});

test("a job an interrupted pull left half written is read again whole, so its records can still disagree", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  writeRows(sink, [{ artifact_id: 1, run_id: 501, run_attempt: 1, job_id: "apply-changelog", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null }]);
  const first = laneRecord({ class: "rate-limit" });
  const half = { run_id: 501, run_attempt: 1, trace_id: traceIdOf(501, 1), check_run_id: 9001, job_name: "apply-changelog", lane: "upstream-apply-changelog", workflow: "upstream-apply-changelog", created_at: iso(NOW - 3600_000), date: "2026-11-02", record: first, job_records: 2 };
  writeFileSync(paths(sink).outcomes, `${JSON.stringify(half)}\n`);
  const deps = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(501)] },
    jobs: { 501: [laneJob(9001)] },
    annotations: { 9001: [annotation(first), annotation(laneRecord({ class: "overloaded" }))] },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(readOutcomes(sink).map((o) => [o.record.class, o.job_records]), [["rate-limit", 2], ["overloaded", 2]]);
  const [row] = readRows(sink);
  assert.deepEqual([row.failure_class, row.failure_class_source], [null, "disagree"]);
});

test("a row's failure class stays null when its run attempt's records disagree, and differs per attempt", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  writeRows(sink, [1, 2].map((attempt) => ({ artifact_id: attempt, run_id: 601, run_attempt: attempt, job_id: "review", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null })));
  const deps = outcomeDeps({
    runs: { "on-issue-triage.yml": [laneRun(601, { attempt: 2 })] },
    jobs: { 601: [laneJob(1, { attempt: 1 }), laneJob(2, { attempt: 1, name: "review-2" }), laneJob(3, { attempt: 2 })] },
    annotations: {
      1: [annotation(laneRecord({ class: "rate-limit", handoff: true }))],
      2: [annotation(laneRecord({ outcome: "success", class: undefined }))],
      3: [annotation(laneRecord({ class: "overloaded" }))],
    },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(readRows(sink).map((r) => [r.failure_class, r.failure_class_source]), [[null, "disagree"], ["overloaded", "lane-outcome"]]);
});

const twoLegRows = (sink, jobIds) => writeRows(sink, jobIds.map((jobId, i) => ({ artifact_id: i + 1, run_id: 801, run_attempt: 1, job_id: jobId, created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null })));
const pullTwoLegs = (sink, records) => {
  const deps = outcomeDeps({
    runs: { "upstream-apply-changelog.yml": [laneRun(801)] },
    jobs: { 801: records.map((_, i) => laneJob(i + 1, { name: `leg-${i + 1}` })) },
    annotations: Object.fromEntries(records.map((record, i) => [i + 1, [annotation(laneRecord(record))]])),
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  return readRows(sink).map((r) => [r.job_id, r.failure_class, r.failure_class_source]);
};

test("in an attempt with one failed and one successful job, each row takes its own job's record by jobId", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  twoLegRows(sink, ["apply-changelog", "verify-env-scrub"]);
  const rows = pullTwoLegs(sink, [{ jobId: "apply-changelog", class: "rate-limit" }, { jobId: "verify-env-scrub", outcome: "success", class: undefined }]);
  assert.deepEqual(rows, [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["verify-env-scrub", null, "lane-outcome"],
  ]);
});

test("two jobs failing with different classes each keep their own class by jobId", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  twoLegRows(sink, ["apply-changelog", "verify-env-scrub"]);
  const rows = pullTwoLegs(sink, [{ jobId: "apply-changelog", class: "rate-limit" }, { jobId: "verify-env-scrub", class: "overloaded" }]);
  assert.deepEqual(rows, [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["verify-env-scrub", "overloaded", "lane-outcome"],
  ]);
});

test("two ci-workflows agent legs of one review attempt, one failed and one passed, each take their own class by the <stage>-<leg-id> jobId their records carry", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  const legs = ["code-review-p01-primary", "security-review-p01-primary"];
  writeRows(sink, legs.map((jobId, i) => ({ artifact_id: i + 1, run_id: 803, run_attempt: 1, job_id: jobId, created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null })));
  const agentRecord = (jobId, fields) => laneRecord({ lane: jobId.replace(/-p01-primary$/, ""), jobId, runId: 803, runAttempt: 1, traceId: "c".repeat(32), parentSpanId: "d".repeat(16), ...fields });
  const deps = outcomeDeps({
    runs: { "on-pull-request-review.yml": [laneRun(803, { path: ".github/workflows/on-pull-request-review.yml" })] },
    jobs: { 803: legs.map((jobId, i) => laneJob(i + 1, { name: `review / ${jobId}`, steps: [{ name: "Report stage outcome", conclusion: "success" }] })) },
    annotations: {
      1: [annotation(agentRecord(legs[0], { class: "rate-limit" }))],
      2: [annotation(agentRecord(legs[1], { outcome: "success", class: undefined }))],
    },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(readRows(sink).map((r) => [r.job_id, r.failure_class, r.failure_class_source]), [
    ["code-review-p01-primary", "rate-limit", "lane-outcome"],
    ["security-review-p01-primary", null, "lane-outcome"],
  ]);
});

test("records with no jobId set every row of the attempt as before, and a row no jobId matches falls back to them alone", () => {
  const old = sinkDir();
  mkdirSync(old, { recursive: true });
  twoLegRows(old, ["apply-changelog", "verify-env-scrub"]);
  assert.deepEqual(pullTwoLegs(old, [{ class: "rate-limit" }, { outcome: "success", class: undefined }]), [
    ["apply-changelog", null, "disagree"],
    ["verify-env-scrub", null, "disagree"],
  ]);
  const agreeing = sinkDir();
  mkdirSync(agreeing, { recursive: true });
  twoLegRows(agreeing, ["apply-changelog", "verify-env-scrub"]);
  assert.deepEqual(pullTwoLegs(agreeing, [{ class: "rate-limit" }, { class: "rate-limit" }]), [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["verify-env-scrub", "rate-limit", "lane-outcome"],
  ]);
  const mixed = sinkDir();
  mkdirSync(mixed, { recursive: true });
  twoLegRows(mixed, ["apply-changelog", "verify-env-scrub", "report"]);
  assert.deepEqual(pullTwoLegs(mixed, [{ jobId: "apply-changelog", class: "rate-limit" }, { jobId: "elsewhere", class: "auth" }, { class: "overloaded" }]), [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["verify-env-scrub", "overloaded", "lane-outcome"],
    ["report", "overloaded", "lane-outcome"],
  ]);
  const unmatched = sinkDir();
  mkdirSync(unmatched, { recursive: true });
  twoLegRows(unmatched, ["apply-changelog", "report"]);
  assert.deepEqual(pullTwoLegs(unmatched, [{ jobId: "apply-changelog", class: "rate-limit" }]), [
    ["apply-changelog", "rate-limit", "lane-outcome"],
    ["report", null, "none"],
  ]);
});

test("pull-outcomes lists each lane workflow's recent runs and then its backlog, stops at its own budget without touching the transcript pull's state, and drains the backlog from the workflow with the oldest cursor", () => {
  const sink = sinkDir();
  const transcriptState = { last_success_at: iso(NOW - 3600_000), resume_cutoff_at: null, gh_calls: 12 };
  seedState(sink, transcriptState);
  const full = outcomeDeps();
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: full }).code, 0);
  assert.deepEqual(full.calls.map((c) => /workflows\/([^/]+)\/runs/.exec(c)?.[1]), [...LANE_WORKFLOWS, ...LANE_WORKFLOWS]);
  const stopped = { ...outcomeDeps(), now: () => NOW + 3600_000, outcomeCallBudget: 3 };
  const result = run(["pull-outcomes", "--sink", sink], { deps: stopped });
  assert.equal(result.code, 0, result.err);
  assert.match(result.out, /gh calls: 3 of 3/);
  const state = stateOf(sink);
  assert.deepEqual({ last_success_at: state.last_success_at, resume_cutoff_at: state.resume_cutoff_at, gh_calls: state.gh_calls }, transcriptState);
  assert.equal(state.outcomes.budget_exhausted, true);
  assert.deepEqual(LANE_WORKFLOWS.slice(2, 4).map((w) => state.outcomes.cursors[w]), [stamp(NOW - 5 * 3600_000), stamp(NOW - 6 * 3600_000)]);
  const resumed = { ...outcomeDeps(), now: () => NOW + 2 * 3600_000 };
  run(["pull-outcomes", "--sink", sink], { deps: resumed });
  assert.equal(/workflows\/([^/]+)\/runs/.exec(resumed.calls[LANE_WORKFLOWS.length])[1], LANE_WORKFLOWS[3]);
  assert.equal(stateOf(sink).outcomes.budget_exhausted, false);
});


/**
 * The lane workflows read from the workflow text: a `uses:` line naming
 * publish-stage-telemetry, run-claude-cli, a ci-workflows lane reusable, or a
 * local reusable that is itself a lane workflow; a workflow_call-only file
 * has no runs of its own.
 */
test("every workflow whose runs write lane-outcome records is in LANE_WORKFLOWS, and nothing else", () => {
  const files = new Map(workflowLines());
  const direct = /^\s+(- )?uses:\s*melodic-software\/ci-workflows\/\.github\/(actions\/(publish-stage-telemetry|run-claude-cli)|workflows\/(explore|implement-work-item|research|review-pull-request|run-agent-stage|run-mutation-tests|scan-architecture|simplify-code|tidy-code|triage-work-item|unblock-pull-request)\.yml)@/;
  const local = (lines) => lines.map((l) => /^\s+(- )?uses:\s*(?:\.|\$)\/\.github\/workflows\/([^\s@]+\.yml)/.exec(l)?.[2]).filter(Boolean);
  const lane = new Set([...files].filter(([, lines]) => lines.some((l) => direct.test(l))).map(([file]) => file));
  for (let grew = true; grew; ) {
    grew = false;
    for (const [file, lines] of files) if (!lane.has(file) && local(lines).some((called) => lane.has(called))) grew = lane.add(file);
  }
  const callOnly = (lines) => {
    const at = lines.findIndex((l) => /^on:/.test(l));
    const triggers = lines.slice(at + 1).filter((l, i, rest) => rest.slice(0, i).every((p) => !/^\S/.test(p)) && /^ {2}[a-z_]+:/.test(l));
    return triggers.length === 1 && /workflow_call/.test(triggers[0]);
  };
  const expected = [...lane].filter((file) => !callOnly(files.get(file))).sort((a, b) => a.localeCompare(b));
  assert.ok(expected.includes("on-pull-request-review.yml") && !expected.includes("pr-run-activity-read.yml"), "a lane caller is in, a reusable is out");
  assert.deepEqual([...LANE_WORKFLOWS].sort((a, b) => a.localeCompare(b)), expected);
});

test("a pull-outcomes pass after a budget stop skips each run attempt it already read, though its jobs held no record", () => {
  const sink = sinkDir();
  const backlog = { runs: { [LANE_WORKFLOWS[0]]: [laneRun(701), laneRun(702)] }, jobs: { 701: [laneJob(71, { conclusion: "success", name: "gate" })], 702: [laneJob(72)] }, annotations: { 72: [annotation(laneRecord({}))] } };
  const first = { ...outcomeDeps(backlog), outcomeCallBudget: 4 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual([...new Set(first.calls.filter((c) => c.includes("/runs/7")).map((c) => /runs\/(\d+)/.exec(c)[1]))], ["701"]);
  const shown = JSON.parse(run(["status", "--sink", sink], { deps: fakeDeps([]) }).out);
  assert.deepEqual({ exhausted: shown.outcomes_budget_exhausted, resume: shown.outcomes_resume_cutoff_at }, { exhausted: true, resume: new Date(NOW - 30 * 86400_000).toISOString() });
  const second = outcomeDeps(backlog);
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.ok(!second.calls.some((c) => c.includes("runs/701/") || c.includes("check-runs/71/")), "the run read before the stop costs no call");
  assert.deepEqual(readOutcomes(sink).map((o) => o.check_run_id), [72]);
});

const jobReads = (deps) => deps.calls.map((c) => /actions\/runs\/(\d+)\/jobs/.exec(c)?.[1]).filter(Boolean).map(Number);
const DAYS = 86400_000;
const caughtUp = (except) => ({ last_success_at: iso(NOW - 3600_000), resume_cutoff_at: iso(NOW - 30 * DAYS), cursors: Object.fromEntries(LANE_WORKFLOWS.filter((w) => w !== except).map((w) => [w, iso(NOW - 6 * 3600_000)])) });

test("pull-outcomes reads every run of a workflow that ran more than the 1,000 a filtered listing returns, oldest first", () => {
  const sink = sinkDir();
  const runs = Array.from({ length: 1500 }, (_, i) => laneRun(10_000 + i, { created: NOW - 20 * DAYS + i * 15 * 60_000 }));
  const deps = { ...outcomeDeps({ runs: { [LANE_WORKFLOWS[0]]: runs } }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(jobReads(deps), runs.map((r) => r.id));
});

test("pull-outcomes reads every run of a burst of more than 1,000 runs within one minute that starts at its cursor", () => {
  const sink = sinkDir();
  const start = NOW - 20 * DAYS;
  const outcomes = caughtUp(LANE_WORKFLOWS[0]);
  seedState(sink, { outcomes: { ...outcomes, cursors: { ...outcomes.cursors, [LANE_WORKFLOWS[0]]: iso(start) } } });
  const runs = Array.from({ length: 1001 }, (_, i) => laneRun(20_000 + i, { created: start + Math.floor((i * 59) / 1001) * 1000 }));
  const deps = { ...outcomeDeps({ runs: { [LANE_WORKFLOWS[0]]: runs } }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(jobReads(deps), runs.map((r) => r.id));
});

test("a budget-stopped pull-outcomes pass leaves the workflow's cursor at its oldest unread run, which status reports and the next pass lists from", () => {
  const sink = sinkDir();
  seedState(sink, { outcomes: caughtUp(LANE_WORKFLOWS[0]) });
  const backlog = { runs: { [LANE_WORKFLOWS[0]]: [laneRun(801, { created: NOW - 20 * DAYS }), laneRun(802, { created: NOW - 10 * DAYS }), laneRun(803, { created: NOW - 5 * DAYS })] } };
  const first = { ...outcomeDeps(backlog), outcomeCallBudget: LANE_WORKFLOWS.length + 3 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(jobReads(first), [801]);
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 10 * DAYS));
  assert.equal(JSON.parse(run(["status", "--sink", sink], { deps: fakeDeps([]) }).out).outcomes_resume_cutoff_at, stamp(NOW - 10 * DAYS));
  const second = outcomeDeps(backlog);
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.ok(second.calls[LANE_WORKFLOWS.length].includes(`created=${encodeURIComponent(stamp(NOW - 10 * DAYS))}`), second.calls[LANE_WORKFLOWS.length]);
  assert.deepEqual(jobReads(second), [802, 803]);
  assert.equal(stateOf(sink).outcomes.resume_cutoff_at, null);
});

test("pull-outcomes reads no job of a first-attempt run whose every job was skipped", () => {
  const sink = sinkDir();
  const deps = outcomeDeps({ runs: { [LANE_WORKFLOWS[0]]: [laneRun(901, { conclusion: "skipped" }), laneRun(902, { conclusion: "skipped", attempt: 2 }), laneRun(903)] } });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(jobReads(deps).sort((a, b) => a - b), [902, 903]);
  assert.match(result.out, /"skipped_runs":1/);
});

test("a run whose read failed holds its workflow's cursor, and the next pass reads only that run again", () => {
  const sink = sinkDir();
  seedState(sink, { outcomes: caughtUp(LANE_WORKFLOWS[0]) });
  const runs = { [LANE_WORKFLOWS[0]]: [laneRun(951, { created: NOW - 20 * DAYS }), laneRun(952, { created: NOW - 10 * DAYS })] };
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
  const later = Array.from({ length: 1200 }, (_, i) => laneRun(30_001 + i, { created: NOW - 19 * DAYS + i * 10 * 60_000 }));
  const runs = { [LANE_WORKFLOWS[0]]: [laneRun(30_000, { created: NOW - 20 * DAYS }), ...later] };
  const first = { ...outcomeDeps({ runs, failing: [30_000] }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(new Set(jobReads(first)), new Set(later.map((r) => r.id)));
  assert.ok(first.calls.some((c) => c.includes("runs/30000/artifacts")), "failed run 30000 failed on artifacts read before jobs");
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 20 * DAYS));
  const second = { ...outcomeDeps({ runs }), outcomeCallBudget: 5000 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [30_000]);
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 6 * 3600_000));
});

const annotationReads = (deps) => deps.calls.map((c) => /check-runs\/(\d+)\/annotations/.exec(c)?.[1]).filter(Boolean).map(Number);

/**
 * Three runs' jobs as the jobs API returned them (`pull-outcomes-jobs.fixture.json`):
 * a PR pipeline run whose two agent legs ran `Report lane outcome` beside
 * setup and verdict jobs, an upstream-apply-changelog run whose gate job
 * skipped `Report the skipped key leg`, and a work-resolve run whose gate job
 * ran `Report API budget`. A skipped job lists no steps.
 */
const capturedJobs = JSON.parse(readFileSync(path.join(import.meta.dirname, "pull-outcomes-jobs.fixture.json"), "utf8"));
const jobsOf = (runId) => Object.entries(capturedJobs).find(([query]) => query.startsWith(`actions/runs/${runId}/jobs?`))[1].jobs;

test("pull-outcomes reads the annotations of a captured job that ran a lane step, under any name a lane step has had, or whose steps are not listed, and of no other job", () => {
  const sink = sinkDir();
  const pipeline = jobsOf(49166786255);
  const changelog = jobsOf(49040255955);
  const work = jobsOf(49211623000);
  const legs = pipeline.filter((job) => job.steps.some((step) => step.name === "Report lane outcome" && step.conclusion === "success"));
  assert.deepEqual(legs.map((job) => job.id), [151248328729, 151248332572]);
  assert.ok(changelog.some((job) => job.conclusion === "success" && job.steps.some((step) => step.name === "Report the skipped key leg" && step.conclusion === "skipped")), "the gate job skipped its lane step");
  assert.ok(work.some((job) => job.steps.some((step) => step.name === "Report API budget" && step.conclusion === "success")), "the gate job ran a report step that writes no record");
  assert.ok([...pipeline, ...changelog, ...work].filter((job) => job.conclusion === "skipped").every((job) => job.steps.length === 0), "a skipped job lists no steps");
  const renamed = ["Record the subscription leg", "Report stage outcome", "Report chunk 1's outcome"].map((name, i) => ({ ...legs[0], id: i + 1, steps: legs[0].steps.map((step) => (step.name === "Report lane outcome" ? { ...step, name } : step)) }));
  const { steps: _unlisted, ...unlisted } = { ...legs[1], id: 4 };
  const deps = outcomeDeps({
    runs: { [LANE_WORKFLOWS[0]]: [laneRun(49166786255, { created: NOW - 4 * 3600_000 }), laneRun(49040255955, { created: NOW - 3 * 3600_000 }), laneRun(49211623000, { created: NOW - 2 * 3600_000 }), laneRun(1101)] },
    jobs: { 49166786255: pipeline, 49040255955: changelog, 49211623000: work, 1101: [...renamed, unlisted] },
    annotations: { 151248328729: [annotation(laneRecord({}))] },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(annotationReads(deps), [151248328729, 151248332572, 1, 2, 3, 4]);
  assert.match(result.out, /"laneless_jobs":10/);
  assert.deepEqual(readOutcomes(sink).map((o) => o.check_run_id), [151248328729]);
});

/**
 * The named steps whose `uses:` line runs publish-stage-telemetry or the local
 * report-lane-otel wrapper; ci-workflows' lane reusables add their own.
 */
test("every workflow step that writes lane-outcome records has a LANE_STEP name", () => {
  const names = new Set(["Report lane outcome", "Report stage outcome"]);
  for (const [file, lines] of workflowLines()) {
    lines.forEach((line, i) => {
      if (!/^\s+(- )?uses:\s*\S*\/\.github\/actions\/(publish-stage-telemetry|report-lane-otel)\b/.test(line)) return;
      const head = lines.slice(0, i + 1).findLast((l) => /^\s+- /.test(l));
      const name = /^\s+- name:\s*(.+?)\s*$/.exec(head)?.[1];
      assert.ok(name, `${file}:${i + 1} names its step`);
      names.add(name);
    });
  }
  assert.ok(names.has("Record the leg") && names.size > 3, "the local steps are found");
  assert.deepEqual([...names].filter((name) => !LANE_STEP.test(name)), []);
});

test("pull-outcomes reads the runs since its last pass before the backlog, and drains the backlog with what is left of its budget", () => {
  const sink = sinkDir();
  const workflow = LANE_WORKFLOWS[0];
  const others = Object.fromEntries(LANE_WORKFLOWS.filter((w) => w !== workflow).map((w) => [w, iso(NOW - 6 * 3600_000)]));
  seedState(sink, { outcomes: { last_attempt_at: iso(NOW - 6 * 3600_000), resume_cutoff_at: iso(NOW - 20 * DAYS), cursors: { ...others, [workflow]: iso(NOW - 20 * DAYS) } } });
  const runs = { runs: { [workflow]: [laneRun(1201, { created: NOW - 20 * DAYS }), laneRun(1202, { created: NOW - 10 * DAYS }), laneRun(1203, { created: NOW - 2 * 3600_000 })] } };
  const first = { ...outcomeDeps(runs), outcomeCallBudget: LANE_WORKFLOWS.length + 2 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(jobReads(first), [1203]);
  let own = stateOf(sink).outcomes;
  assert.deepEqual([own.budget_exhausted, own.cursors[workflow], own.resume_cutoff_at], [true, stamp(NOW - 20 * DAYS), stamp(NOW - 20 * DAYS)]);
  const second = outcomeDeps(runs);
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [1201, 1202]);
  own = stateOf(sink).outcomes;
  assert.deepEqual([own.budget_exhausted, own.cursors[workflow], own.resume_cutoff_at], [false, stamp(NOW - 6 * 3600_000), null]);
});

test("a recent read the budget cut short joins the next pass's backlog, so the next pass still reads the newest runs first", () => {
  const sink = sinkDir();
  const workflow = LANE_WORKFLOWS[0];
  const lastPass = iso(NOW - 3 * DAYS - 6 * 3600_000);
  seedState(sink, { outcomes: { last_attempt_at: iso(NOW - 3 * DAYS), cursors: Object.fromEntries(LANE_WORKFLOWS.map((w) => [w, lastPass])) } });
  const runs = { runs: { [workflow]: [laneRun(1301, { created: NOW - 3 * DAYS }), laneRun(1302, { created: NOW - 2 * DAYS }), laneRun(1303, { created: NOW - 3600_000 })] } };
  const first = { ...outcomeDeps(runs), outcomeCallBudget: 3 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: first }).code, 0);
  assert.deepEqual(jobReads(first), [1301]);
  assert.equal(stateOf(sink).outcomes.cursors[workflow], stamp(NOW - 2 * DAYS));
  const second = { ...outcomeDeps(runs), now: () => NOW + DAYS, outcomeCallBudget: LANE_WORKFLOWS.length + 2 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: second }).code, 0);
  assert.deepEqual(jobReads(second), [1303]);
  const third = { ...outcomeDeps(runs), now: () => NOW + DAYS };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: third }).code, 0);
  assert.deepEqual(jobReads(third), [1302]);
});

test("a first pull-outcomes pass reads the last 6 hours before the 30-day backlog", () => {
  const sink = sinkDir();
  const runs = { runs: { [LANE_WORKFLOWS[0]]: [laneRun(1401, { created: NOW - 20 * DAYS }), laneRun(1402, { created: NOW - 2 * 3600_000 })] } };
  const deps = { ...outcomeDeps(runs), outcomeCallBudget: LANE_WORKFLOWS.length + 2 };
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps }).code, 0);
  assert.deepEqual(jobReads(deps), [1402]);
  assert.equal(stateOf(sink).outcomes.resume_cutoff_at, stamp(NOW - 30 * DAYS));
});

const otelArtifact = (id, name, overrides = {}) => ({
  id,
  name,
  expired: false,
  size_in_bytes: 512,
  created_at: iso(NOW - 3600_000),
  ...overrides,
});

test("pull-outcomes prefers zipped automation-otel-* artifacts, deduplicates lifecycle events, preserves span duration and githubCalls, joins by jobId, and skips jobs/annotations calls", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  writeRows(sink, [
    { artifact_id: 1, run_id: 5101, run_attempt: 1, job_id: "code-review-p01-primary", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null },
    { artifact_id: 2, run_id: 5101, run_attempt: 1, job_id: "security-review-p01-primary", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null },
  ]);
  const codeSpan = {
    resourceSpans: [
      {
        scopeSpans: [
          {
            spans: [
              {
                traceId: "a".repeat(32),
                spanId: "1".repeat(16),
                parentSpanId: "2".repeat(16),
                attributes: [
                  { key: "automation.duration_ms", value: { intValue: 42000 } },
                  { key: "automation.github_calls.github_token.requests", value: { intValue: 18 } },
                  { key: "automation.github_calls.github_token.graphql", value: { intValue: 4 } },
                  { key: "automation.github_calls.github_token.not_modified", value: { intValue: 3 } },
                ],
              },
            ],
          },
        ],
      },
    ],
  };
  const codeEvent = {
    schemaVersion: 1,
    eventId: "evt-code-1",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3500_000),
    traceId: "a".repeat(32),
    spanId: "1".repeat(16),
    stage: "code-review",
    outcome: "failure",
    runRef: { runId: "5101", runAttempt: 1 },
    dispatchMetadata: {
      lane: "code-review",
      legId: "p01-primary",
      credential: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN",
      failureClass: "rate-limit",
      maxTurns: "25",
      turns: 14,
      handoff: "false",
    },
  };
  const secEvent = {
    schemaVersion: 1,
    eventId: "evt-sec-1",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3400_000),
    traceId: "a".repeat(32),
    spanId: "3".repeat(16),
    stage: "security-review",
    outcome: "success",
    runRef: { runId: "5101", runAttempt: 1 },
    dispatchMetadata: {
      lane: "security-review",
      legId: "p01-primary",
      credential: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN",
      githubCalls: { githubToken: { requests: 9, graphql: 1, notModified: 0 } },
    },
  };
  const nonClaudeSummary = {
    schemaVersion: 1,
    eventId: "evt-verdict-1",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3300_000),
    stage: "review",
    outcome: "success",
    runRef: { runId: "5101", runAttempt: 1 },
    dispatchMetadata: { pipelineName: "review-pull-request" },
  };
  const deps = outcomeDeps({
    runs: { "on-pull-request-review.yml": [laneRun(5101, { path: ".github/workflows/on-pull-request-review.yml" })] },
    artifacts: {
      5101: [
        otelArtifact(91001, "automation-otel-code-review-p01-primary-1"),
        otelArtifact(91002, "automation-otel-security-review-p01-primary-1"),
        otelArtifact(91003, "automation-otel-review-22905-5101-1"),
      ],
    },
    artifactBytes: {
      91001: fakeZipOf({
        "telemetry.jsonl": `${JSON.stringify(codeSpan)}\n${JSON.stringify(codeEvent)}\n`,
        "lifecycle-event.v1.jsonl": `${JSON.stringify(codeEvent)}\n`,
      }),
      91002: fakeZipOf({ "lifecycle-event.v1.jsonl": `${JSON.stringify(secEvent)}\n` }),
      91003: fakeZipOf({ "lifecycle-event.v1.jsonl": `${JSON.stringify(nonClaudeSummary)}\n` }),
    },
    jobs: {
      5101: [
        laneJob(81001, { name: "Review Code / Run Agent", steps: [{ name: "Report stage outcome", conclusion: "success" }] }),
        laneJob(81002, { name: "Review Security / Run Agent", steps: [{ name: "Report stage outcome", conclusion: "success" }] }),
      ],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.equal(annotationReads(deps).length, 0, "no /annotations call when every lane job in the attempt is covered by clean automation-otel-* artifacts");
  const outcomes = readOutcomes(sink);
  assert.equal(outcomes.length, 2, "deduplicates telemetry.jsonl + lifecycle-event.v1.jsonl and ignores non-Claude verdict artifact");
  const codeRow = outcomes.find((o) => o.check_run_id === 91001);
  assert.deepEqual(
    {
      jobId: codeRow.record.jobId,
      cls: codeRow.record.class,
      durationMs: codeRow.record.durationMs,
      parentSpanId: codeRow.record.parentSpanId,
      githubCalls: codeRow.record.githubCalls,
      credential: codeRow.record.credential,
    },
    {
      jobId: "code-review-p01-primary",
      cls: "rate-limit",
      durationMs: 42000,
      parentSpanId: "2".repeat(16),
      githubCalls: { githubToken: { requests: 18, graphql: 4, notModified: 3 } },
      credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" },
    },
  );
  assert.deepEqual(
    readRows(sink).map((r) => [r.job_id, r.failure_class, r.failure_class_source]),
    [
      ["code-review-p01-primary", "rate-limit", "lane-outcome"],
      ["security-review-p01-primary", null, "lane-outcome"],
    ],
  );
  const rerun = outcomeDeps({
    runs: { "on-pull-request-review.yml": [laneRun(5101, { path: ".github/workflows/on-pull-request-review.yml" })] },
    artifacts: { 5101: [otelArtifact(91001, "automation-otel-code-review-p01-primary-1")] },
  });
  assert.equal(run(["pull-outcomes", "--sink", sink], { deps: rerun }).code, 0);
  assert.equal(rerun.calls.filter((c) => c.includes("/zip")).length, 0, "known artifact is not downloaded again");
});

test("pull-outcomes supports archive:false raw JSON and JSONL automation-otel-* artifacts including direct eval lane-outcome payloads", () => {
  const sink = sinkDir();
  const evalDirect = {
    schemaVersion: 1,
    kind: "lane-outcome",
    lane: "plugin-eval",
    stage: "evals",
    legId: "suite-subscription",
    outcome: "failure",
    failureClass: "max-turns",
    fallbackReason: "api-keys-disabled",
    turns: 12,
    maxTurns: 12,
    durationMs: 91000,
    costUsd: 0.42,
    credential: { role: "EVALS", kind: "oauth-token", secret: "EVALS_CLAUDE_CODE_OAUTH_TOKEN" },
    traceId: "b".repeat(32),
    spanId: "4".repeat(16),
    runId: 5202,
    runAttempt: 1,
  };
  const rawJsonLifecycle = {
    schemaVersion: 1,
    eventId: "evt-raw-json-1",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3500_000),
    stage: "agent-leg",
    outcome: "success",
    runRef: { runId: "5202", runAttempt: 1 },
    dispatchMetadata: {
      lane: "upstream-apply-changelog",
      legId: "apply-changelog",
      credential: "ISSUE_LANE_CLAUDE_API_KEY",
      githubCalls: { lanesApp: { requests: 7, graphql: 2, notModified: 1 } },
    },
  };
  const deps = outcomeDeps({
    runs: { "pr-run-plugin-evals.yml": [laneRun(5202, { path: ".github/workflows/pr-run-plugin-evals.yml" })] },
    artifacts: {
      5202: [
        otelArtifact(92001, "automation-otel-evals-5202-1-suite-subscription"),
        otelArtifact(92002, "automation-otel-agent-leg-5202-1"),
      ],
    },
    artifactBytes: {
      92001: Buffer.from(`${JSON.stringify({ resourceSpans: [] })}\n${JSON.stringify(evalDirect)}\n`),
      92002: Buffer.from(JSON.stringify(rawJsonLifecycle)),
    },
  });
  deps.unzip = () => {
    throw new Error("archive:false raw JSON/JSONL must not invoke unzip");
  };
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  const outcomes = readOutcomes(sink);
  assert.equal(outcomes.length, 2);
  const evalRow = outcomes.find((o) => o.check_run_id === 92001);
  assert.deepEqual(
    {
      lane: evalRow.record.lane,
      jobId: evalRow.record.jobId,
      cls: evalRow.record.class,
      fallback: evalRow.record.fallback,
      costUsd: evalRow.record.costUsd,
    },
    {
      lane: "plugin-eval",
      jobId: "suite-subscription",
      cls: "max-turns",
      fallback: { reason: "api-keys-disabled" },
      costUsd: 0.42,
    },
  );
  const rawRow = outcomes.find((o) => o.check_run_id === 92002);
  assert.deepEqual(
    {
      jobId: rawRow.record.jobId,
      credential: rawRow.record.credential,
      githubCalls: rawRow.record.githubCalls,
    },
    {
      jobId: "apply-changelog",
      credential: { secret: "ISSUE_LANE_CLAUDE_API_KEY", kind: "api-key", role: "ISSUE_LANE" },
      githubCalls: { lanesApp: { requests: 7, graphql: 2, notModified: 1 } },
    },
  );
});

test("pull-outcomes falls back to check-run annotations when automation-otel-* artifacts are expired, and holds cursor on transient artifact download errors", () => {
  const sink = sinkDir();
  seedState(sink, { outcomes: caughtUp(LANE_WORKFLOWS[0]) });
  const deps = outcomeDeps({
    runs: {
      [LANE_WORKFLOWS[0]]: [
        laneRun(5301, { created: NOW - 20 * DAYS }),
        laneRun(5302, { created: NOW - 10 * DAYS }),
      ],
    },
    artifacts: {
      5301: [otelArtifact(93001, "automation-otel-expired-1", { expired: true })],
      5302: [otelArtifact(93002, "automation-otel-flaky-1")],
    },
    jobs: { 5301: [laneJob(83001)] },
    annotations: { 83001: [annotation(laneRecord({ runId: 5301, runAttempt: 1, class: "overloaded" }))] },
    failing: [93002],
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(
    readOutcomes(sink).map((o) => ({ run: o.run_id, check: o.check_run_id, cls: o.record.class })),
    [{ run: 5301, check: 83001, cls: "overloaded" }],
  );
  assert.equal(stateOf(sink).outcomes.cursors[LANE_WORKFLOWS[0]], stamp(NOW - 10 * DAYS));
  assert.match(stateOf(sink).outcomes.last_error, /artifact-zip/);
});

test("pull-outcomes resolves lifecycle traceparent and runRef.id/attempt against captured OTLP span fixtures", () => {
  const sink = sinkDir();
  const capturedPath = path.join(import.meta.dirname, "..", "fixtures", "ci-automation-verdict", "otel-review-dispatch-telemetry.jsonl");
  const [spanLine, eventLine] = readFileSync(capturedPath, "utf8").trim().split(/\r?\n/).map((line) => JSON.parse(line));
  spanLine.resourceSpans[0].scopeSpans[0].spans[0].attributes.push(
    { key: "automation.credential_ref", value: { stringValue: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN" } },
    { key: "automation.github_calls.github_token.requests", value: { intValue: 11 } },
  );
  const { runId: _r, runAttempt: _a, ...metaWithoutDupIds } = eventLine.dispatchMetadata;
  const capturedEvent = { ...eventLine, dispatchMetadata: { ...metaWithoutDupIds, legId: "p01-primary" } };
  const runId = Number(capturedEvent.runRef.id);
  const deps = outcomeDeps({
    runs: { "on-pull-request-review.yml": [laneRun(runId, { path: ".github/workflows/on-pull-request-review.yml" })] },
    artifacts: { [runId]: [otelArtifact(94001, "automation-otel-review-p01-primary-1")] },
    artifactBytes: {
      94001: fakeZipOf({
        "telemetry.jsonl": `${JSON.stringify(spanLine)}\n${JSON.stringify(capturedEvent)}\n`,
      }),
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  const outcomes = readOutcomes(sink);
  assert.equal(outcomes.length, 1);
  assert.deepEqual(
    {
      runId: outcomes[0].record.runId,
      runAttempt: outcomes[0].record.runAttempt,
      traceId: outcomes[0].record.traceId,
      spanId: outcomes[0].record.spanId,
      parentSpanId: outcomes[0].record.parentSpanId,
      durationMs: outcomes[0].record.durationMs,
      githubCalls: outcomes[0].record.githubCalls,
    },
    {
      runId,
      runAttempt: 1,
      traceId: "3987df1220c1e579fa92b983a8b9252c",
      spanId: "4bedea9cef598991",
      parentSpanId: "cdc51e7352254e96",
      durationMs: 0,
      githubCalls: { githubToken: { requests: 11, graphql: 0, notModified: 0 } },
    },
  );
});

test("pull-outcomes retains annotation fallback for earlier uncovered run attempts when a rerun only has an unexpired OTel artifact for the latest attempt", () => {
  const sink = sinkDir();
  mkdirSync(sink, { recursive: true });
  writeRows(sink, [
    { artifact_id: 1, run_id: 5401, run_attempt: 1, job_id: "code-review-p01-primary", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null },
    { artifact_id: 2, run_id: 5401, run_attempt: 2, job_id: "code-review-p01-primary", created_at: iso(NOW - 3500_000), date: "2026-11-02", transcript: null },
  ]);
  const attempt2Event = {
    schemaVersion: 1,
    eventId: "evt-attempt-2",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3500_000),
    traceparent: `00-${"e".repeat(32)}-${"f".repeat(16)}-01`,
    stage: "code-review",
    outcome: "success",
    runRef: { id: "5401", attempt: 2 },
    dispatchMetadata: { lane: "code-review", legId: "p01-primary", credential: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN" },
  };
  const deps = outcomeDeps({
    runs: { "on-pull-request-review.yml": [laneRun(5401, { attempt: 2, path: ".github/workflows/on-pull-request-review.yml" })] },
    artifacts: {
      5401: [
        otelArtifact(95001, "automation-otel-code-review-p01-primary-1", { expired: true }),
        otelArtifact(95002, "automation-otel-code-review-p01-primary-2"),
      ],
    },
    artifactBytes: { 95002: Buffer.from(JSON.stringify(attempt2Event)) },
    jobs: {
      5401: [
        laneJob(85001, { attempt: 1, name: "review / code-review-p01-primary", steps: [{ name: "Report stage outcome", conclusion: "success" }] }),
        laneJob(85002, { attempt: 2, name: "review / code-review-p01-primary", steps: [{ name: "Report stage outcome", conclusion: "success" }] }),
      ],
    },
    annotations: {
      85001: [annotation(laneRecord({ lane: "code-review", jobId: "code-review-p01-primary", runId: 5401, runAttempt: 1, class: "rate-limit" }))],
      85002: [annotation(laneRecord({ lane: "code-review", jobId: "code-review-p01-primary", runId: 5401, runAttempt: 2, outcome: "success", class: undefined }))],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(annotationReads(deps), [85001], "reads annotations only for uncovered attempt 1, skipping attempt 2 covered by OTel");
  assert.deepEqual(
    readOutcomes(sink).map((o) => ({ attempt: o.run_attempt, source: o.check_run_id, cls: o.record.class ?? null })),
    [
      { attempt: 2, source: 95002, cls: null },
      { attempt: 1, source: 85001, cls: "rate-limit" },
    ],
  );
  assert.deepEqual(
    readRows(sink).map((r) => [r.run_attempt, r.failure_class, r.failure_class_source]),
    [
      [1, "rate-limit", "lane-outcome"],
      [2, null, "lane-outcome"],
    ],
  );
});

test("pull-outcomes falls back per leg within one attempt when a second leg's OTel artifact is missing, expired, undecodable, or rejected", () => {
  const codeEvent = {
    schemaVersion: 1,
    eventId: "evt-leg-code-1",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3500_000),
    traceparent: `00-${"a".repeat(32)}-${"1".repeat(16)}-01`,
    stage: "code-review",
    outcome: "success",
    runRef: { id: "5501", attempt: 1 },
    dispatchMetadata: { lane: "code-review", legId: "p01-primary", credential: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN" },
  };
  const rejectedSecEvent = {
    schemaVersion: 1,
    eventId: "evt-leg-sec-bad",
    eventType: "stage.completed",
    timestamp: iso(NOW - 3500_000),
    traceparent: `00-${"a".repeat(32)}-${"2".repeat(16)}-01`,
    stage: "security-review",
    outcome: "failure",
    runRef: { id: "5501", attempt: 1 },
    dispatchMetadata: { lane: "security-review", legId: "p01-primary", credential: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN" },
  };
  const cases = [
    { name: "missing", extraArtifacts: [], extraBytes: {} },
    { name: "expired", extraArtifacts: [otelArtifact(96002, "automation-otel-security-review-p01-primary-1", { expired: true })], extraBytes: {} },
    { name: "undecodable", extraArtifacts: [otelArtifact(96002, "automation-otel-security-review-p01-primary-1")], extraBytes: { 96002: Buffer.from("not-json-or-zip") } },
    { name: "rejected", extraArtifacts: [otelArtifact(96002, "automation-otel-security-review-p01-primary-1")], extraBytes: { 96002: Buffer.from(JSON.stringify(rejectedSecEvent)) } },
  ];
  for (const scenario of cases) {
    const sink = sinkDir();
    mkdirSync(sink, { recursive: true });
    writeRows(sink, [
      { artifact_id: 1, run_id: 5501, run_attempt: 1, job_id: "code-review-p01-primary", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null },
      { artifact_id: 2, run_id: 5501, run_attempt: 1, job_id: "security-review-p01-primary", created_at: iso(NOW - 3600_000), date: "2026-11-02", transcript: null },
    ]);
    const deps = outcomeDeps({
      runs: { "on-pull-request-review.yml": [laneRun(5501, { path: ".github/workflows/on-pull-request-review.yml" })] },
      artifacts: { 5501: [otelArtifact(96001, "automation-otel-code-review-p01-primary-1"), ...scenario.extraArtifacts] },
      artifactBytes: { 96001: Buffer.from(JSON.stringify(codeEvent)), ...scenario.extraBytes },
      jobs: {
        5501: [
          laneJob(86001, { name: "Review Code / Run Agent", steps: [{ name: "Report stage outcome", conclusion: "success" }] }),
          laneJob(86002, { name: "Review Security / Run Agent", steps: [{ name: "Report stage outcome", conclusion: "success" }] }),
        ],
      },
      annotations: {
        86001: [annotation(laneRecord({ lane: "code-review", jobId: "code-review-p01-primary", runId: 5501, runAttempt: 1, outcome: "success", class: undefined, credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" } }))],
        86002: [annotation(laneRecord({ lane: "security-review", jobId: "security-review-p01-primary", runId: 5501, runAttempt: 1, class: "overloaded", credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" } }))],
      },
    });
    const result = run(["pull-outcomes", "--sink", sink], { deps });
    assert.equal(result.code, 0, `${scenario.name}: ${result.err}`);
    assert.deepEqual(
      readOutcomes(sink).map((o) => ({ source: o.check_run_id, jobId: o.record.jobId, cls: o.record.class ?? null })),
      [
        { source: 96001, jobId: "code-review-p01-primary", cls: null },
        { source: 86002, jobId: "security-review-p01-primary", cls: "overloaded" },
      ],
      scenario.name,
    );
    assert.deepEqual(
      readRows(sink).map((r) => [r.job_id, r.failure_class, r.failure_class_source]),
      [
        ["code-review-p01-primary", null, "lane-outcome"],
        ["security-review-p01-primary", "overloaded", "lane-outcome"],
      ],
      scenario.name,
    );
  }
});
