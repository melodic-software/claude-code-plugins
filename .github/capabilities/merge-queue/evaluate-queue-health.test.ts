// test-scope: .github/capabilities/merge-queue/evaluate-queue-health.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/classify-ejection.ts .github/scripts/pr-pipeline/dependabot-policy.mjs lib/yaml-subset.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import type { MergeQueuePolicy } from "./config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY } from "./config.ts";
import { evaluateWatchdogFindings } from "./evaluate-queue-health.ts";

function watchdogPolicyWith(
  overrides: Partial<MergeQueuePolicy["watchdog"]>,
): MergeQueuePolicy {
  return Object.freeze({
    ...DEFAULT_MERGE_QUEUE_POLICY,
    watchdog: Object.freeze({
      ...DEFAULT_MERGE_QUEUE_POLICY.watchdog,
      ...overrides,
    }),
  });
}

const NOW = new Date("2026-12-17T18:00:00Z");
const SHA = "4e3f2a1b0c9d8e7f6a5b4c3d2e1f0a9b8c7d6e5f";

test("incident #22430 replay emits FileBlockerIssue for stale unqueued release PR and stale fragment", () => {
  const result = evaluateWatchdogFindings(
    {
      openReleasePr: {
        number: 22430,
        headRefName: "release/plugins",
        headSha: SHA,
        createdAt: "2026-12-16T22:00:00Z",
        updatedAt: "2026-12-17T12:00:00Z",
        isInMergeQueue: false,
        mergeable: "MERGEABLE",
        labels: [],
        ejectionCountOnHead: 3,
        lastRemovalReason: "failed_checks",
      },
      oldestUnconsumedFragment: {
        path: ".changes/review/2026-12-16-fix.md",
        createdAt: "2026-12-16T10:00:00Z",
      },
      ejectedRegularPrs: [],
    },
    DEFAULT_MERGE_QUEUE_POLICY,
    NOW,
  );

  assert.equal(result.enabled, true);
  assert.equal(result.intents.length, 2);
  const [releaseIntent, fragmentIntent] = result.intents;
  assert.equal(releaseIntent?.kind, "FileBlockerIssue");
  if (releaseIntent?.kind === "FileBlockerIssue") {
    assert.equal(releaseIntent.cause, "stale-release-pr");
    assert.equal(releaseIntent.prNumber, 22430);
    assert.equal(releaseIntent.ageHours, 20);
    assert.equal(releaseIntent.thresholdHours, 16);
  }
  assert.equal(fragmentIntent?.kind, "FileBlockerIssue");
  if (fragmentIntent?.kind === "FileBlockerIssue") {
    assert.equal(fragmentIntent.cause, "stale-unconsumed-fragment");
    assert.equal(fragmentIntent.fragmentPath, ".changes/review/2026-12-16-fix.md");
    assert.equal(fragmentIntent.ageHours, 32);
    assert.equal(fragmentIntent.thresholdHours, 28);
  }
});

test("escalates regular PRs stranded past grace window including merge_conflict ejections", () => {
  const result = evaluateWatchdogFindings(
    {
      openReleasePr: null,
      oldestUnconsumedFragment: null,
      ejectedRegularPrs: [
        {
          number: 22501,
          headRefName: "feat/stranded-conflict",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          mergeable: "CONFLICTING",
          labels: [],
          lastRemovedAt: "2026-12-17T17:00:00Z",
          lastRemovalReason: "merge_conflict",
        },
        {
          number: 22502,
          headRefName: "feat/fresh-ejection",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T17:30:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22503,
          headRefName: "feat/already-escalated",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: ["needs-human"],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22504,
          headRefName: "release/plugins",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22505,
          headRefName: "feat/manual-dequeue",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "manually_removed",
        },
        {
          number: 22506,
          headRefName: "feat/unblock-running",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
          hasRecentUnblockAttempt: true,
        },
      ],
    },
    DEFAULT_MERGE_QUEUE_POLICY,
    NOW,
  );

  assert.equal(result.intents.length, 1);
  assert.deepEqual(result.intents[0], {
    kind: "EscalateStrandedPr",
    prNumber: 22501,
    headRefName: "feat/stranded-conflict",
    headSha: SHA,
    removalReason: "merge_conflict",
    strandedMinutes: 60,
    graceMinutes: 45,
    detail:
      'PR #22501 has been stranded outside the merge queue for 60m after "merge_conflict" (grace window 45m).',
  });

  const skipReasons = new Map(result.skipped.map((entry) => [entry.subject, entry.reason]));
  assert.equal(skipReasons.get("pr:#22502"), "within-grace-window");
  assert.equal(skipReasons.get("pr:#22503"), "already-held-or-escalated");
  assert.equal(skipReasons.get("pr:#22504"), "owned-branch");
  assert.equal(skipReasons.get("pr:#22505"), "non-actionable-removal-reason");
  assert.equal(skipReasons.get("pr:#22506"), "unblock-in-flight");
});

test("respects human hold labels, invalid timestamps, and tunable watchdog policy", () => {
  const heldResult = evaluateWatchdogFindings(
    {
      openReleasePr: {
        number: 22430,
        headRefName: "release/plugins",
        headSha: SHA,
        createdAt: "2026-12-16T00:00:00Z",
        updatedAt: "2026-12-16T00:00:00Z",
        isInMergeQueue: false,
        labels: ["do-not-merge"],
      },
      oldestUnconsumedFragment: {
        path: ".changes/a/bad.md",
        createdAt: "not-a-date",
      },
      ejectedRegularPrs: [
        {
          number: 22510,
          headRefName: "feat/bad-ts",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "invalid",
          lastRemovalReason: "failed_checks",
        },
      ],
    },
    DEFAULT_MERGE_QUEUE_POLICY,
    NOW,
  );
  assert.equal(heldResult.intents.length, 0);
  const skipMap = new Map(heldResult.skipped.map((entry) => [entry.subject, entry.reason]));
  assert.equal(skipMap.get("release-pr:#22430"), "human-hold-label");
  assert.equal(skipMap.get("fragment:.changes/a/bad.md"), "invalid-timestamp");
  assert.equal(skipMap.get("pr:#22510"), "invalid-timestamp");

  const tunedPolicy = watchdogPolicyWith({
    strandedPrGraceMinutes: 15,
  });
  const tunedResult = evaluateWatchdogFindings(
    {
      openReleasePr: null,
      oldestUnconsumedFragment: null,
      ejectedRegularPrs: [
        {
          number: 22511,
          headRefName: "feat/short-grace",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T17:40:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22512,
          headRefName: "feat/already-session-escalated",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: ["needs-session"],
          lastRemovedAt: "2026-12-17T17:40:00Z",
          lastRemovalReason: "failed_checks",
        },
      ],
    },
    tunedPolicy,
    NOW,
  );
  assert.equal(tunedResult.intents.length, 1);
  assert.equal(tunedResult.intents[0]?.kind, "EscalateStrandedPr");
  assert.equal(
    tunedResult.skipped.some(
      (entry) => entry.subject === "pr:#22512" && entry.reason === "already-held-or-escalated",
    ),
    true,
  );

  const disabledPolicy = watchdogPolicyWith({ enabled: false });
  const disabledResult = evaluateWatchdogFindings(
    {
      openReleasePr: null,
      oldestUnconsumedFragment: { path: ".changes/a/old.md", createdAt: "2026-12-15T00:00:00Z" },
      ejectedRegularPrs: [],
    },
    disabledPolicy,
    NOW,
  );
  assert.equal(disabledResult.enabled, false);
  assert.equal(disabledResult.intents.length, 0);
});

test("rejects invalid clock Date, fails closed on truncated labels or forks, and deduplicates stranded PR entries", () => {
  assert.throws(
    () =>
      evaluateWatchdogFindings(
        {
          openReleasePr: {
            number: 22430,
            headRefName: "release/plugins",
            headSha: SHA,
            createdAt: "2026-12-17T08:00:00Z",
            updatedAt: "2026-12-17T08:00:00Z",
            isInMergeQueue: false,
            labels: [],
          },
          oldestUnconsumedFragment: null,
          ejectedRegularPrs: [],
        },
        DEFAULT_MERGE_QUEUE_POLICY,
        new Date("invalid"),
      ),
    RangeError,
  );

  const res = evaluateWatchdogFindings(
    {
      openReleasePr: {
        number: 22430,
        headRefName: "release/plugins",
        headSha: SHA,
        createdAt: "2026-12-16T00:00:00Z",
        updatedAt: "2026-12-16T00:00:00Z",
        isInMergeQueue: false,
        labels: [],
        labelsTruncated: true,
      },
      oldestUnconsumedFragment: {
        path: ".changes/a/future.md",
        createdAt: "2026-12-18T00:00:00Z",
      },
      ejectedRegularPrs: [
        {
          number: 22601,
          headRefName: "feat/fork",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isCrossRepository: true,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22602,
          headRefName: "feat/trunc-labels",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          labelsTruncated: true,
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22603,
          headRefName: "feat/dup",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
        },
        {
          number: 22603,
          headRefName: "feat/dup",
          headSha: SHA,
          isInMergeQueue: false,
          isDraft: false,
          isTrustedAuthor: true,
          labels: [],
          lastRemovedAt: "2026-12-17T16:00:00Z",
          lastRemovalReason: "failed_checks",
        },
      ],
    },
    DEFAULT_MERGE_QUEUE_POLICY,
    NOW,
  );

  assert.equal(res.intents.length, 1);
  assert.equal(res.intents[0]?.kind, "EscalateStrandedPr");
  if (res.intents[0]?.kind === "EscalateStrandedPr") {
    assert.equal(res.intents[0].prNumber, 22603);
  }
  const skipReasons = new Map(res.skipped.map((entry) => [entry.subject, entry.reason]));
  assert.equal(skipReasons.get("release-pr:#22430"), "labels-truncated");
  assert.equal(skipReasons.get("fragment:.changes/a/future.md"), "within-age-threshold");
  assert.equal(skipReasons.get("pr:#22601"), "pr-is-fork");
  assert.equal(skipReasons.get("pr:#22602"), "labels-truncated");
  assert.equal(skipReasons.get("pr:#22603"), "duplicate-pr");
});

test("records why a stale release PR or fragment is skipped", () => {
  const { releaseCircuitBreaker } = DEFAULT_MERGE_QUEUE_POLICY;
  const quietPolicy = {
    ...DEFAULT_MERGE_QUEUE_POLICY,
    releaseCircuitBreaker: {
      ...releaseCircuitBreaker,
      blockerIssue: { ...releaseCircuitBreaker.blockerIssue, enabled: false },
    },
  };
  const skipReasons = (createdAt: string, policy = DEFAULT_MERGE_QUEUE_POLICY) =>
    evaluateWatchdogFindings(
      {
        openReleasePr: {
          number: 7,
          headRefName: "release/plugins",
          headSha: "a".repeat(40),
          createdAt,
          updatedAt: createdAt,
          isInMergeQueue: false,
          labels: [],
        },
        oldestUnconsumedFragment: { path: ".changes/a/x.md", createdAt },
        ejectedRegularPrs: [],
      },
      policy,
      new Date("2026-12-17T12:00:00Z"),
    ).skipped.map(({ subject, reason }) => `${subject} ${reason}`);
  const both = (reason: string) => [`release-pr:#7 ${reason}`, `fragment:.changes/a/x.md ${reason}`];
  assert.deepEqual(skipReasons("not-a-date"), both("invalid-timestamp"));
  assert.deepEqual(skipReasons("2026-12-17T11:59:00Z", quietPolicy), both("within-age-threshold"));
  assert.deepEqual(skipReasons("2026-01-01T00:00:00Z", quietPolicy), both("blocker-issue-disabled"));
  assert.deepEqual(skipReasons("2026-01-01T00:00:00Z"), []);
});
