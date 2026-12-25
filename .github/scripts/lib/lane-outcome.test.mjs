import assert from "node:assert/strict";
import { test } from "node:test";

import { readRecord, validRecord } from "./lane-outcome.mjs";

const BASE = {
  v: 1,
  lane: "pr-review",
  outcome: "failure",
  credential: { secret: "CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" },
};

test("review-unposted and shell-failed are known classes", () => {
  for (const cls of ["review-unposted", "shell-failed"]) {
    assert.equal(validRecord({ ...BASE, class: cls }).class, cls, cls);
  }
});

test("a shell-failed success record keeps shellFailed", () => {
  const record = validRecord({ ...BASE, outcome: "success", shellFailed: true });
  assert.equal(record.shellFailed, true);
  assert.equal(validRecord({ ...BASE, outcome: "success", shellFailed: "yes" }), null);
});

test("an unknown class in the enum's kebab shape is kept as written, with the record", () => {
  const record = validRecord({ ...BASE, class: "later-class", turns: 3 });
  assert.equal(record.class, "later-class");
  assert.equal(record.turns, 3);
  assert.equal(
    readRecord(`x lane-outcome ${JSON.stringify({ ...BASE, class: "later-class" })} tail`).class,
    "later-class",
  );
});

test("a validated record reads back unchanged", () => {
  for (const fields of [
    { class: "later-class" },
    { class: "review-unposted" },
    { outcome: "success", shellFailed: true },
    { class: "max-turns", jobId: "check-intent-2" },
  ]) {
    const once = validRecord({ ...BASE, ...fields, unknownKey: 1 });
    assert.deepEqual(validRecord(JSON.parse(JSON.stringify(once))), once, JSON.stringify(fields));
  }
});

test("a jobId in the transcript artifact's job-key shape is kept, and any other is dropped with the record kept", () => {
  assert.equal(
    validRecord({ ...BASE, class: "max-turns", jobId: "check-intent" }).jobId,
    "check-intent",
  );
  for (const jobId of ["check intent", "a/b", "-lead", "x".repeat(101), 7, null]) {
    assert.deepEqual(
      validRecord({ ...BASE, class: "max-turns", jobId }),
      { ...BASE, class: "max-turns" },
      String(jobId),
    );
  }
});

test("a class that is not an enum-shaped token makes the record unreadable", () => {
  for (const cls of ["rate limited", "Rate-Limit", "x".repeat(41), 7, null]) {
    assert.equal(validRecord({ ...BASE, class: cls }), null, String(cls));
  }
});

test("a lane's record that skipped its API key leg is read with its api-keys-disabled reason, and an unknown reason is still no record", () => {
  const record = {
    v: 1,
    lane: "intake-triage",
    outcome: "success",
    credential: {
      secret: "ISSUE_LANE_CLAUDE_CODE_OAUTH_TOKEN",
      kind: "oauth-token",
      role: "ISSUE_LANE",
    },
    fallback: { reason: "api-keys-disabled" },
    turns: 3,
    maxTurns: 20,
    durationMs: 5990,
    costUsd: 0.0115488,
    runId: 49409451860,
    runAttempt: 1,
    traceId: "32eba15bc4fb4449ee8d4fdacb86a911",
    spanId: "e5a3fd93a153e2cf",
    usage: { input: 4, output: 736, cacheRead: 12928, cacheCreation: 722 },
    windows: { seven_day: { resetsAt: "2026-12-16T05:00:00Z", status: "allowed" } },
    models: ["claude-sonnet-5-5"],
  };
  const message = (fields) =>
    `intake-triage completed. lane-outcome ${JSON.stringify({ ...record, ...fields })} Findings (if any) are in the PR comments.`;
  assert.deepEqual(readRecord(message({})), record);
  assert.equal(readRecord(message({ fallback: { reason: "made-up-reason" } })), null);
});

test("a record that continues its pipeline's trace keeps its parentSpanId, and one out of the W3C parent-id shape makes it unreadable", () => {
  const traced = {
    ...BASE,
    outcome: "success",
    traceId: "a".repeat(32),
    spanId: "e5a3fd93a153e2cf",
    parentSpanId: "9b2bd54ea8abb541",
  };
  assert.deepEqual(
    readRecord(`code-review completed. lane-outcome ${JSON.stringify(traced)}`),
    traced,
  );
  for (const parentSpanId of ["9B2BD54EA8ABB541", "9b2bd54e", 7]) {
    assert.equal(validRecord({ ...traced, parentSpanId }), null, String(parentSpanId));
  }
});

test("a failure with no class at all is still no record", () => {
  assert.equal(validRecord(BASE), null);
});
