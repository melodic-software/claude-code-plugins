// test-scope: .github/capabilities/plugin-release/circuit-breaker.ts .github/capabilities/merge-queue/config.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import type { MergeQueuePolicy } from "../merge-queue/config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY } from "../merge-queue/config.ts";
import type { ReleasePrCircuitSnapshot } from "./circuit-breaker.ts";
import { evaluateReleaseCircuitBreaker } from "./circuit-breaker.ts";

function cbPolicyWith(
  overrides: Partial<MergeQueuePolicy["releaseCircuitBreaker"]>,
): MergeQueuePolicy {
  return Object.freeze({
    ...DEFAULT_MERGE_QUEUE_POLICY,
    releaseCircuitBreaker: Object.freeze({
      ...DEFAULT_MERGE_QUEUE_POLICY.releaseCircuitBreaker,
      ...overrides,
    }),
  });
}

const HEAD_SHA = "4e3f2a1b0c9d8e7f6a5b4c3d2e1f0a9b8c7d6e5f";
const BASE_SHA = "1111111111111111111111111111111111111111";
const NEXT_MAIN_SHA = "2222222222222222222222222222222222222222";

function baseSnapshot(overrides: Partial<ReleasePrCircuitSnapshot> = {}): ReleasePrCircuitSnapshot {
  return {
    prNumber: 22430,
    headSha: HEAD_SHA,
    baseSha: BASE_SHA,
    currentMainSha: BASE_SHA,
    isInMergeQueue: false,
    hasHoldLabel: false,
    mergeable: "MERGEABLE",
    prCiState: "success",
    mainTouchedReleaseFiles: false,
    rebuildsOnCurrentBase: 0,
    ejectionsOnHead: [],
    activeBlocker: null,
    ...overrides,
  };
}

test("incident #22430 lifecycle: enqueue -> retry 1st ejection -> trip-blocker on 2nd -> hold-waiting-for-main -> resume when main advances", () => {
  const initial = evaluateReleaseCircuitBreaker(baseSnapshot(), DEFAULT_MERGE_QUEUE_POLICY);
  assert.equal(initial.action, "enqueue");
  if (initial.action === "enqueue") {
    assert.equal(initial.reason, "checks-green");
  }

  const afterFirstEjection = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      ejectionsOnHead: [
        {
          reason: "failed_checks",
          beforeCommitOid: HEAD_SHA,
          createdAt: "2026-12-17T08:00:00Z",
          failingChecks: ["Check Plugins"],
        },
      ],
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(afterFirstEjection.action, "enqueue");
  if (afterFirstEjection.action === "enqueue") {
    assert.equal(afterFirstEjection.reason, "retry-after-ejection");
    assert.equal(afterFirstEjection.actionableEjectionCount, 1);
  }

  const afterSecondEjection = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      ejectionsOnHead: [
        {
          reason: "failed_checks",
          beforeCommitOid: HEAD_SHA,
          createdAt: "2026-12-17T08:00:00Z",
          failingChecks: ["Check Plugins"],
        },
        {
          reason: "failed_checks",
          beforeCommitOid: HEAD_SHA,
          createdAt: "2026-12-17T08:15:00Z",
          failingChecks: ["Check Plugins"],
        },
      ],
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(afterSecondEjection.action, "trip-blocker");
  if (afterSecondEjection.action === "trip-blocker") {
    assert.equal(afterSecondEjection.reason, "ejection-threshold-reached");
    assert.equal(afterSecondEjection.trippedBaseSha, BASE_SHA);
    assert.equal(afterSecondEjection.actionableEjectionCount, 2);
    assert.deepEqual(afterSecondEjection.repeatedFailingChecks, ["Check Plugins"]);
    assert.equal(afterSecondEjection.fileBlockerIssue, true);
  }

  const holding = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      activeBlocker: {
        issueNumber: 22999,
        trippedBaseSha: BASE_SHA,
        trippedHeadSha: HEAD_SHA,
      },
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(holding.action, "hold-waiting-for-main");
  if (holding.action === "hold-waiting-for-main") {
    assert.equal(holding.reason, "blocker-active-for-base");
    assert.equal(holding.blockerIssueNumber, 22999);
  }

  const resumed = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      currentMainSha: NEXT_MAIN_SHA,
      activeBlocker: {
        issueNumber: 22999,
        trippedBaseSha: BASE_SHA,
        trippedHeadSha: HEAD_SHA,
      },
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(resumed.action, "resume");
  if (resumed.action === "resume") {
    assert.equal(resumed.previousBaseSha, BASE_SHA);
    assert.equal(resumed.newMainSha, NEXT_MAIN_SHA);
    assert.equal(resumed.blockerIssueNumber, 22999);
    assert.equal(resumed.shouldRebuild, true);
  }

  const rebuiltHead = "7777777777777777777777777777777777777777";
  const postResumeEnqueue = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      headSha: rebuiltHead,
      baseSha: NEXT_MAIN_SHA,
      currentMainSha: NEXT_MAIN_SHA,
      prCiState: "success",
      activeBlocker: {
        issueNumber: 22999,
        trippedBaseSha: BASE_SHA,
        trippedHeadSha: HEAD_SHA,
      },
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(postResumeEnqueue.action, "enqueue");
  if (postResumeEnqueue.action === "enqueue") {
    assert.equal(postResumeEnqueue.reason, "checks-green");
    assert.equal(postResumeEnqueue.headSha, rebuiltHead);
    assert.equal(postResumeEnqueue.baseSha, NEXT_MAIN_SHA);
  }
});

test("rebuilds on merge conflict or stale base within budget, and trips when rebuild budget is exhausted", () => {
  const conflictRebuild = evaluateReleaseCircuitBreaker(
    baseSnapshot({ mergeable: "CONFLICTING", rebuildsOnCurrentBase: 0 }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(conflictRebuild.action, "rebuild");
  if (conflictRebuild.action === "rebuild") {
    assert.equal(conflictRebuild.reason, "merge-conflict");
  }

  const staleEjectionRebuild = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      currentMainSha: NEXT_MAIN_SHA,
      rebuildsOnCurrentBase: 0,
      ejectionsOnHead: [
        {
          reason: "failed_checks",
          beforeCommitOid: HEAD_SHA,
          createdAt: "2026-12-17T08:00:00Z",
        },
      ],
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(staleEjectionRebuild.action, "rebuild");
  if (staleEjectionRebuild.action === "rebuild") {
    assert.equal(staleEjectionRebuild.reason, "ejected-behind-main");
    assert.equal(staleEjectionRebuild.targetBaseSha, NEXT_MAIN_SHA);
  }

  const exhausted = evaluateReleaseCircuitBreaker(
    baseSnapshot({ mergeable: "CONFLICTING", rebuildsOnCurrentBase: 1 }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(exhausted.action, "trip-blocker");
  if (exhausted.action === "trip-blocker") {
    assert.equal(exhausted.reason, "rebuild-budget-exhausted");
  }
});

test("trips on PR CI failure at main tip, ignores non-actionable removals, and holds when queued/held/pending", () => {
  const ciFailAtTip = evaluateReleaseCircuitBreaker(
    baseSnapshot({ prCiState: "failure" }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(ciFailAtTip.action, "trip-blocker");
  if (ciFailAtTip.action === "trip-blocker") {
    assert.equal(ciFailAtTip.reason, "pr-ci-failure-at-tip");
  }

  const manualRemovalsOnly = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      ejectionsOnHead: [
        {
          reason: "manually_removed",
          beforeCommitOid: HEAD_SHA,
          createdAt: "2026-12-17T08:00:00Z",
        },
        {
          reason: "manually_removed",
          beforeCommitOid: HEAD_SHA,
          createdAt: "2026-12-17T08:05:00Z",
        },
      ],
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(manualRemovalsOnly.action, "enqueue");

  assert.equal(
    evaluateReleaseCircuitBreaker(
      baseSnapshot({ isInMergeQueue: true }),
      DEFAULT_MERGE_QUEUE_POLICY,
    ).action,
    "hold-waiting-for-main",
  );
  assert.equal(
    evaluateReleaseCircuitBreaker(baseSnapshot({ hasHoldLabel: true }), DEFAULT_MERGE_QUEUE_POLICY)
      .action,
    "hold-waiting-for-main",
  );
  assert.equal(
    evaluateReleaseCircuitBreaker(
      baseSnapshot({ prCiState: "pending" }),
      DEFAULT_MERGE_QUEUE_POLICY,
    ).action,
    "hold-waiting-for-main",
  );
});

test("config tunability controls thresholds, auto-resume, tip failure trip, and breaker enable flag", () => {
  const twoEjectionsSnapshot = baseSnapshot({
    ejectionsOnHead: [
      {
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T08:00:00Z",
        failingChecks: ["Check A"],
      },
      {
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T08:05:00Z",
        failingChecks: ["Check B"],
      },
    ],
  });

  const higherThresholdPolicy = cbPolicyWith({
    tripAfterEjections: 3,
    tripAfterSameCheckFailures: 2,
  });
  assert.equal(
    evaluateReleaseCircuitBreaker(twoEjectionsSnapshot, higherThresholdPolicy).action,
    "enqueue",
  );

  const sameCheckTripPolicy = cbPolicyWith({
    tripAfterEjections: 5,
    tripAfterSameCheckFailures: 2,
  });
  const sameCheckSnapshot = baseSnapshot({
    ejectionsOnHead: [
      {
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T08:00:00Z",
        failingChecks: ["Check Plugins"],
      },
      {
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T08:05:00Z",
        failingChecks: ["Check Plugins"],
      },
    ],
  });
  const sameCheckTrip = evaluateReleaseCircuitBreaker(sameCheckSnapshot, sameCheckTripPolicy);
  assert.equal(sameCheckTrip.action, "trip-blocker");
  if (sameCheckTrip.action === "trip-blocker") {
    assert.equal(sameCheckTrip.reason, "same-check-failure-threshold-reached");
  }

  const noAutoResumePolicy = cbPolicyWith({
    autoResumeOnMainAdvance: false,
  });
  const heldOnAdvance = evaluateReleaseCircuitBreaker(
    baseSnapshot({
      currentMainSha: NEXT_MAIN_SHA,
      activeBlocker: {
        issueNumber: 22999,
        trippedBaseSha: BASE_SHA,
        trippedHeadSha: HEAD_SHA,
      },
    }),
    noAutoResumePolicy,
  );
  assert.equal(heldOnAdvance.action, "hold-waiting-for-main");
  if (heldOnAdvance.action === "hold-waiting-for-main") {
    assert.equal(heldOnAdvance.reason, "auto-resume-disabled");
  }

  const noTipTripPolicy = cbPolicyWith({
    tripOnPrCiFailureAtTip: false,
  });
  const heldOnTipFail = evaluateReleaseCircuitBreaker(
    baseSnapshot({ prCiState: "failure" }),
    noTipTripPolicy,
  );
  assert.equal(heldOnTipFail.action, "hold-waiting-for-main");
  if (heldOnTipFail.action === "hold-waiting-for-main") {
    assert.equal(heldOnTipFail.reason, "ci-failed-awaiting-fix");
  }

  const disabledBreakerPolicy = cbPolicyWith({ enabled: false });
  assert.equal(
    evaluateReleaseCircuitBreaker(twoEjectionsSnapshot, disabledBreakerPolicy).action,
    "enqueue",
  );
  assert.equal(
    evaluateReleaseCircuitBreaker(
      baseSnapshot({
        activeBlocker: {
          issueNumber: 22999,
          trippedBaseSha: BASE_SHA,
          trippedHeadSha: HEAD_SHA,
        },
      }),
      disabledBreakerPolicy,
    ).action,
    "enqueue",
  );
});

test("rebuilds onto newer main instead of prematurely tripping on ejections from an older base, and trips if rebuild budget is spent", () => {
  const behindMainAfterTwoEjections = baseSnapshot({
    baseSha: BASE_SHA,
    currentMainSha: NEXT_MAIN_SHA,
    rebuildsOnCurrentBase: 0,
    ejectionsOnHead: [
      {
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T08:00:00Z",
        failingChecks: ["Check Plugins"],
      },
      {
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T08:10:00Z",
        failingChecks: ["Check Plugins"],
      },
    ],
  });
  const rebuildDecision = evaluateReleaseCircuitBreaker(
    behindMainAfterTwoEjections,
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(rebuildDecision.action, "rebuild");
  if (rebuildDecision.action === "rebuild") {
    assert.equal(rebuildDecision.reason, "ejected-behind-main");
    assert.equal(rebuildDecision.targetBaseSha, NEXT_MAIN_SHA);
  }

  const budgetExhausted = evaluateReleaseCircuitBreaker(
    { ...behindMainAfterTwoEjections, rebuildsOnCurrentBase: 1 },
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(budgetExhausted.action, "trip-blocker");
  if (budgetExhausted.action === "trip-blocker") {
    assert.equal(budgetExhausted.reason, "rebuild-budget-exhausted");
    assert.equal(budgetExhausted.trippedBaseSha, NEXT_MAIN_SHA);
  }

  const explicitSameCheck = evaluateReleaseCircuitBreaker(
    baseSnapshot({ sameCheckFailureCount: 2 }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(explicitSameCheck.action, "trip-blocker");
  if (explicitSameCheck.action === "trip-blocker") {
    assert.equal(explicitSameCheck.reason, "same-check-failure-threshold-reached");
  }
});
