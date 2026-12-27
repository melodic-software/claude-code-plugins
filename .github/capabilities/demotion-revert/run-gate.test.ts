// test-scope: .github/capabilities/demotion-revert/run-gate.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  ACTIONS_BOT_LOGIN,
  evaluateRerunPoll,
  evaluateRunGate,
  type RunGateInput,
  resolveConfirmWaitPolls,
  shouldSkipCancelledRun,
} from "./run-gate.ts";

const VALID_SHA = "0123456789abcdef0123456789abcdef01234567";

const BASE_INPUT: RunGateInput = {
  workflow: "PR Require Checks",
  event: "schedule",
  conclusion: "failure",
  attempt: "2",
  branch: "main",
  repo: "o/r",
  targetRepo: "o/r",
  sha: VALID_SHA,
  eventName: "workflow_run",
};

test("evaluateRunGate maps each post-merge workflow/event pair and ignores non-signals", () => {
  assert.deepEqual(evaluateRunGate(BASE_INPUT), {
    outcome: "proceed",
    signal: "schedule",
    passed: false,
    quiet: false,
    attempt: 2,
    checkCancelledZeroJobs: false,
  });

  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, event: "workflow_dispatch" }), {
    outcome: "proceed",
    signal: "dispatch",
    passed: false,
    quiet: false,
    attempt: 2,
    checkCancelledZeroJobs: false,
  });

  assert.deepEqual(
    evaluateRunGate({
      ...BASE_INPUT,
      workflow: "Post Merge Detect Silent Revert",
      event: "push",
      attempt: "1",
    }),
    {
      outcome: "proceed",
      signal: "canary",
      passed: false,
      quiet: false,
      attempt: 1,
      checkCancelledZeroJobs: false,
    },
  );

  const nonSignal = evaluateRunGate({ ...BASE_INPUT, event: "pull_request" });
  assert.deepEqual(nonSignal, {
    outcome: "ignore",
    reason: "not-post-merge-signal",
    message: "PR Require Checks on pull_request is not a post-merge signal",
    exitCode: 0,
  });
});

test("evaluateRunGate handles every conclusion outcome across full runs and canary runs", () => {
  for (const conclusion of ["failure", "timed_out", "startup_failure", "cancelled"]) {
    const decision = evaluateRunGate({ ...BASE_INPUT, conclusion });
    assert.equal(decision.outcome, "proceed", conclusion);
    if (decision.outcome === "proceed") {
      assert.equal(decision.passed, false);
      assert.equal(decision.quiet, false);
      assert.equal(decision.checkCancelledZeroJobs, conclusion === "cancelled");
    }
  }

  const canaryCancelled = evaluateRunGate({
    ...BASE_INPUT,
    workflow: "Post Merge Detect Silent Revert",
    event: "push",
    conclusion: "cancelled",
  });
  assert.equal(canaryCancelled.outcome, "proceed");
  if (canaryCancelled.outcome === "proceed") {
    assert.equal(canaryCancelled.checkCancelledZeroJobs, false);
  }

  assert.deepEqual(
    evaluateRunGate({ ...BASE_INPUT, conclusion: "action_required", eventName: "workflow_run" }),
    {
      outcome: "ignore",
      reason: "conclusion-not-actionable",
      message: "PR Require Checks concluded action_required: nothing to file",
      exitCode: 0,
    },
  );

  const dispatchActionRequired = evaluateRunGate({
    ...BASE_INPUT,
    conclusion: "action_required",
    eventName: "workflow_dispatch",
  });
  assert.equal(dispatchActionRequired.outcome, "proceed");
  if (dispatchActionRequired.outcome === "proceed") {
    assert.equal(dispatchActionRequired.quiet, false);
    assert.equal(dispatchActionRequired.passed, false);
  }

  const canaryActionRequired = evaluateRunGate({
    ...BASE_INPUT,
    workflow: "Post Merge Detect Silent Revert",
    event: "push",
    conclusion: "action_required",
  });
  assert.equal(canaryActionRequired.outcome, "proceed");
  if (canaryActionRequired.outcome === "proceed") {
    assert.equal(canaryActionRequired.quiet, true);
    assert.equal(canaryActionRequired.passed, false);
  }

  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, conclusion: "success", attempt: "1" }), {
    outcome: "ignore",
    reason: "passed-attempt-1",
    message: "PR Require Checks passed on attempt 1: nothing to file",
    exitCode: 0,
  });

  const rerunSuccess = evaluateRunGate({ ...BASE_INPUT, conclusion: "success", attempt: "2" });
  assert.equal(rerunSuccess.outcome, "proceed");
  if (rerunSuccess.outcome === "proceed") {
    assert.equal(rerunSuccess.passed, true);
    assert.equal(rerunSuccess.quiet, false);
  }

  const canarySuccessAttempt1 = evaluateRunGate({
    ...BASE_INPUT,
    workflow: "Post Merge Detect Silent Revert",
    event: "push",
    conclusion: "success",
    attempt: "1",
  });
  assert.equal(canarySuccessAttempt1.outcome, "proceed");
  if (canarySuccessAttempt1.outcome === "proceed") {
    assert.equal(canarySuccessAttempt1.passed, false);
    assert.equal(canarySuccessAttempt1.quiet, true);
  }

  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, conclusion: "neutral" }), {
    outcome: "ignore",
    reason: "conclusion-not-actionable",
    message: "PR Require Checks concluded neutral: nothing to file",
    exitCode: 0,
  });

  const canaryNeutral = evaluateRunGate({
    ...BASE_INPUT,
    workflow: "Post Merge Detect Silent Revert",
    event: "push",
    conclusion: "neutral",
  });
  assert.equal(canaryNeutral.outcome, "proceed");
  if (canaryNeutral.outcome === "proceed") {
    assert.equal(canaryNeutral.quiet, true);
  }
});

test("evaluateRunGate rejects off-main, fork repo, malformed SHA, and invalid attempt", () => {
  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, branch: "feature" }), {
    outcome: "ignore",
    reason: "not-main-branch",
    message: "the run is not on this repository's main branch",
    exitCode: 0,
  });
  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, repo: "fork/r" }), {
    outcome: "ignore",
    reason: "not-main-branch",
    message: "the run is not on this repository's main branch",
    exitCode: 0,
  });
  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, sha: "not-a-sha" }), {
    outcome: "error",
    reason: "invalid-sha",
    message: "::error::head SHA 'not-a-sha' is not a full commit SHA",
    exitCode: 1,
  });
  assert.deepEqual(evaluateRunGate({ ...BASE_INPUT, attempt: "0" }), {
    outcome: "error",
    reason: "invalid-attempt",
    message: "::error::run attempt '0' is not a positive integer",
    exitCode: 1,
  });
});

test("shouldSkipCancelledRun, resolveConfirmWaitPolls, and evaluateRerunPoll cover all branches", () => {
  assert.deepEqual(shouldSkipCancelledRun(0, "PR Require Checks"), {
    skip: true,
    message:
      "PR Require Checks was cancelled before any job started (a newer dispatch replaced it): nothing to file",
  });
  assert.deepEqual(shouldSkipCancelledRun(3, "PR Require Checks"), { skip: false });
  assert.deepEqual(shouldSkipCancelledRun(null, "PR Require Checks"), { skip: false });

  assert.deepEqual(resolveConfirmWaitPolls(2, "octocat", "workflow_run", 30), {
    shouldPoll: false,
    triggerRerun: false,
    polls: 0,
  });
  assert.deepEqual(resolveConfirmWaitPolls(1, ACTIONS_BOT_LOGIN, "workflow_run", 30), {
    shouldPoll: false,
    triggerRerun: false,
    polls: 0,
  });
  assert.deepEqual(resolveConfirmWaitPolls(1, ACTIONS_BOT_LOGIN, "workflow_dispatch", 25), {
    shouldPoll: true,
    triggerRerun: false,
    polls: 25,
  });
  assert.deepEqual(resolveConfirmWaitPolls(1, ACTIONS_BOT_LOGIN, "workflow_dispatch", 99), {
    shouldPoll: true,
    triggerRerun: false,
    polls: 60,
  });
  assert.deepEqual(resolveConfirmWaitPolls(1, ACTIONS_BOT_LOGIN, "workflow_dispatch", null), {
    shouldPoll: true,
    triggerRerun: false,
    polls: 40,
  });
  assert.deepEqual(resolveConfirmWaitPolls(1, "octocat", "workflow_run", 45), {
    shouldPoll: true,
    triggerRerun: true,
    polls: 20,
  });

  assert.deepEqual(evaluateRerunPoll(2, "completed", "success"), {
    action: "passed",
    attempt: 2,
    message: "attempt 2, the re-run of the failed jobs, passed: nothing to file",
  });
  assert.deepEqual(evaluateRerunPoll(2, "completed", "failure"), {
    action: "failed-rerun",
    attempt: 2,
  });
  assert.deepEqual(evaluateRerunPoll(2, "in_progress", ""), { action: "keep-polling" });
  assert.deepEqual(evaluateRerunPoll(1, "completed", "failure"), { action: "keep-polling" });
});
