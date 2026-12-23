// test-scope: scripts/lane-transcripts/*
// test-scope: scripts/fixtures/ci-automation-verdict/otel-review-dispatch-telemetry.jsonl
import assert from "node:assert/strict";
import { mkdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { LANE_WORKFLOWS } from "./pull.mjs";
import { iso, MARKER, NOW, REPO_ID, run, seedState, sinkDir, stateOf } from "./pull-fixtures.mjs";
import { readOutcomes, readRows, writeRows } from "./store.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const DAYS = 86400_000;
const stamp = (ms) => new Date(ms).toISOString();
const annotation = (record) => ({
  annotation_level: "notice",
  message: `Lane stopped. lane-outcome ${JSON.stringify(record)} Last SDK result: ${MARKER}`,
});
const laneRecord = (fields) => ({
  v: 1,
  lane: "upstream-apply-changelog",
  outcome: "failure",
  class: "max-turns",
  credential: { secret: "CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" },
  ...fields,
});
const laneRun = (id, { attempt = 1, path: workflowPath = ".github/workflows/upstream-apply-changelog.yml", created = NOW - 3600_000 } = {}) => ({
  id,
  run_attempt: attempt,
  name: path.basename(workflowPath, ".yml"),
  path: workflowPath,
  conclusion: "success",
  repository: { id: REPO_ID },
  head_repository: { id: REPO_ID },
  created_at: iso(created),
});
const laneJob = (id, { attempt = 1, conclusion = "failure", name = "apply-changelog", steps = [{ name: "Record the leg", conclusion: "success" }] } = {}) => ({
  id,
  run_attempt: attempt,
  name,
  conclusion,
  completed_at: iso(NOW - 3600_000),
  steps,
});
const otelArtifact = (id, name, overrides = {}) => ({
  id,
  name,
  expired: false,
  size_in_bytes: 512,
  created_at: iso(NOW - 3600_000),
  ...overrides,
});
const fakeZipOf = (entries) => Buffer.from(JSON.stringify(entries));
const caughtUp = (except) => ({
  last_success_at: iso(NOW - 3600_000),
  resume_cutoff_at: iso(NOW - 30 * DAYS),
  cursors: Object.fromEntries(LANE_WORKFLOWS.filter((w) => w !== except).map((w) => [w, iso(NOW - 6 * 3600_000)])),
});

function listedPage(runs, created, page) {
  const [from, to] = decodeURIComponent(created).split("..").map(Date.parse);
  const matched = runs
    .filter((r) => Date.parse(r.created_at) >= from && Date.parse(r.created_at) <= to)
    .sort((a, b) => Date.parse(b.created_at) - Date.parse(a.created_at));
  return { total_count: matched.length, workflow_runs: matched.slice((page - 1) * 100, page * 100) };
}

function pageOne(map, id, page) {
  return page === "1" ? (map[id] ?? []) : [];
}

function otelGhResponse(url, ctx) {
  let m = /actions\/workflows\/([^/]+)\/runs\?created=([^&]+)&status=completed&per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify(listedPage(ctx.runs[m[1]] ?? [], m[2], Number(m[3]))));
  if (ctx.failing.some((id) => url.includes(`runs/${id}/`) || url.includes(`artifacts/${id}/`))) {
    throw Object.assign(new Error("HTTP 502"), { status: 1 });
  }
  m = /actions\/runs\/(\d+)\/artifacts\?per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify({ artifacts: pageOne(ctx.artifacts, m[1], m[2]) }));
  m = /actions\/artifacts\/(\d+)\/zip$/.exec(url);
  if (m) {
    const payload = ctx.artifactBytes[m[1]];
    if (payload === undefined) throw Object.assign(new Error("HTTP 404"), { status: 1 });
    return Buffer.isBuffer(payload) ? payload : Buffer.from(payload);
  }
  m = /actions\/runs\/(\d+)\/jobs\?filter=all&per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify({ jobs: pageOne(ctx.jobs, m[1], m[2]) }));
  m = /check-runs\/(\d+)\/annotations\?per_page=100&page=(\d+)$/.exec(url);
  if (m) return Buffer.from(JSON.stringify(pageOne(ctx.annotations, m[1], m[2])));
  throw Object.assign(new Error(`unexpected gh call: ${url}`), { status: 9 });
}

function otelDeps({ runs = {}, artifacts = {}, artifactBytes = {}, jobs = {}, annotations = {}, failing = [] } = {}) {
  const calls = [];
  return {
    calls,
    now: () => NOW,
    sleep: () => {},
    gh(args) {
      calls.push(args[1]);
      return otelGhResponse(args[1], { runs, artifacts, artifactBytes, jobs, annotations, failing });
    },
    unzip(args) {
      const entries = JSON.parse(readFileSync(args[1], "utf8"));
      if (args[0] === "-Z1") return Buffer.from(`${Object.keys(entries).join("\n")}\n`);
      if (args[0] === "-p") return Buffer.from(entries[args[2]]);
      throw new Error(`unexpected unzip args: ${args.join(" ")}`);
    },
  };
}

test("pull-outcomes prefers zipped automation-otel-* artifacts, deduplicates lifecycle events and duplicate annotations, preserves span duration and githubCalls, and joins by jobId", () => {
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
  const deps = otelDeps({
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
    annotations: {
      81001: [
        annotation(
          laneRecord({
            lane: "code-review",
            jobId: "code-review-p01-primary",
            runId: 5101,
            runAttempt: 1,
            class: "rate-limit",
            spanId: "1".repeat(16),
            credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" },
          }),
        ),
      ],
      81002: [
        annotation(
          laneRecord({
            lane: "security-review",
            jobId: "security-review-p01-primary",
            runId: 5101,
            runAttempt: 1,
            outcome: "success",
            class: undefined,
            spanId: "3".repeat(16),
            credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" },
          }),
        ),
      ],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  const outcomes = readOutcomes(sink);
  assert.equal(outcomes.length, 2, "keeps OTel rows without duplicating annotation copies or storing non-Claude verdict");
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
  const rerun = otelDeps({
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
  const deps = otelDeps({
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
  const deps = otelDeps({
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
  const deps = otelDeps({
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
  const deps = otelDeps({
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
      85001: [annotation(laneRecord({ lane: "code-review", jobId: "code-review-p01-primary", runId: 5401, runAttempt: 1, class: "rate-limit", credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" } }))],
      85002: [annotation(laneRecord({ lane: "code-review", jobId: "code-review-p01-primary", runId: 5401, runAttempt: 2, outcome: "success", class: undefined, credential: { secret: "REVIEW_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token", role: "REVIEW" } }))],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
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
  const malformedSpans = { resourceSpans: [{ scopeSpans: {} }, { scopeSpans: [{ spans: [{ spanId: "2".repeat(16), attributes: {}, startTimeUnixNano: "1.5", endTimeUnixNano: "abc" }] }] }] };
  const cases = [
    { name: "missing", extraArtifacts: [], extraBytes: {} },
    { name: "malformed spans", extraArtifacts: [otelArtifact(96002, "automation-otel-security-review-p01-primary-1")], extraBytes: { 96002: Buffer.from(JSON.stringify(malformedSpans)) } },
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
    const deps = otelDeps({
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

test("pull-outcomes still recovers a second job's annotation when one non-LANE_STEP job yields two OTel leg keys", () => {
  const sink = sinkDir();
  const evalLegRecord = {
    schemaVersion: 1,
    kind: "lane-outcome",
    lane: "plugin-eval",
    stage: "evals",
    legId: "eval-browser-dispatch-key",
    outcome: "success",
    credential: { role: "EVALS", kind: "api-key", secret: "EVALS_CLAUDE_API_KEY" },
    traceId: "c".repeat(32),
    spanId: "5".repeat(16),
    runId: 5601,
    runAttempt: 1,
  };
  const evalSuiteRecord = {
    schemaVersion: 1,
    kind: "lane-outcome",
    lane: "plugin-eval",
    stage: "evals",
    legId: "suite-key",
    outcome: "success",
    credential: { role: "EVALS", kind: "api-key", secret: "EVALS_CLAUDE_API_KEY" },
    traceId: "c".repeat(32),
    spanId: "6".repeat(16),
    runId: 5601,
    runAttempt: 1,
  };
  const deps = otelDeps({
    runs: { "pr-run-plugin-evals.yml": [laneRun(5601, { path: ".github/workflows/pr-run-plugin-evals.yml" })] },
    artifacts: {
      5601: [
        otelArtifact(97001, "automation-otel-eval-leg-5601-1-suite-key"),
        otelArtifact(97002, "automation-otel-evals-5601-1-suite-key"),
      ],
    },
    artifactBytes: {
      97001: Buffer.from(JSON.stringify(evalLegRecord)),
      97002: Buffer.from(JSON.stringify(evalSuiteRecord)),
    },
    jobs: {
      5601: [
        laneJob(87001, { name: "Run Eval", conclusion: "success", steps: [{ name: "Publish eval leg telemetry", conclusion: "success" }] }),
        laneJob(87002, { name: "Check Key Credit", conclusion: "success", steps: [{ name: "Report the skipped key leg", conclusion: "success" }] }),
      ],
    },
    annotations: {
      87002: [
        annotation(
          laneRecord({
            lane: "plugin-eval",
            jobId: "key",
            runId: 5601,
            runAttempt: 1,
            outcome: "skip",
            class: "credit-stop",
            credential: { role: "EVALS", kind: "api-key", secret: "EVALS_CLAUDE_API_KEY" },
          }),
        ),
      ],
    },
  });
  const result = run(["pull-outcomes", "--sink", sink], { deps });
  assert.equal(result.code, 0, result.err);
  assert.deepEqual(
    readOutcomes(sink).map((o) => ({ source: o.check_run_id, jobId: o.record.jobId, cls: o.record.class ?? null })),
    [
      { source: 97001, jobId: "eval-browser-dispatch-key", cls: null },
      { source: 97002, jobId: "suite-key", cls: null },
      { source: 87002, jobId: "key", cls: "credit-stop" },
    ],
  );
});
