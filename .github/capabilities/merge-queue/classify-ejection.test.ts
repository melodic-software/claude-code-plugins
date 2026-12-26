// test-scope: .github/capabilities/merge-queue/classify-ejection.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/queue-ref.ts .github/scripts/pr-pipeline/dependabot-policy.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import type { MergeQueueEjectionSnapshot } from "./classify-ejection.ts";
import { classifyMergeQueueEjection } from "./classify-ejection.ts";
import type { MergeQueuePolicy } from "./config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY } from "./config.ts";

function policyWith(overrides: {
  readonly ownedBranchPrefixes?: readonly string[];
  readonly unblock?: Partial<MergeQueuePolicy["unblock"]>;
  readonly releaseCircuitBreaker?: Partial<MergeQueuePolicy["releaseCircuitBreaker"]>;
}): MergeQueuePolicy {
  return Object.freeze({
    ...DEFAULT_MERGE_QUEUE_POLICY,
    ...(overrides.ownedBranchPrefixes
      ? { ownedBranchPrefixes: Object.freeze([...overrides.ownedBranchPrefixes]) }
      : {}),
    unblock: Object.freeze({
      ...DEFAULT_MERGE_QUEUE_POLICY.unblock,
      ...overrides.unblock,
    }),
    releaseCircuitBreaker: Object.freeze({
      ...DEFAULT_MERGE_QUEUE_POLICY.releaseCircuitBreaker,
      ...overrides.releaseCircuitBreaker,
    }),
  });
}

const PR_HEAD_SHA = "4e3f2a1b0c9d8e7f6a5b4c3d2e1f0a9b8c7d6e5f";
const MERGE_GROUP_SHA = "9f8e7d6c5b4a39281706f5e4d3c2b1a09f8e7d6c";
const BASE_SHA = "1111111111111111111111111111111111111111";

function regularSnapshot(
  overrides: {
    readonly workflowRun?: Partial<MergeQueueEjectionSnapshot["workflowRun"]>;
    readonly pullRequest?: Partial<MergeQueueEjectionSnapshot["pullRequest"]>;
  } = {},
): MergeQueueEjectionSnapshot {
  return {
    workflowRun: {
      runId: 50079999999,
      event: "merge_group",
      conclusion: "failure",
      headBranch: `gh-readonly-queue/main/pr-22510-${BASE_SHA}`,
      headSha: MERGE_GROUP_SHA,
      baseSha: BASE_SHA,
      failedJobs: [{ name: "Check Plugins", conclusion: "failure" }],
      ...overrides.workflowRun,
    },
    pullRequest: {
      number: 22510,
      state: "OPEN",
      isDraft: false,
      isCrossRepository: false,
      isInMergeQueue: false,
      headRefName: "feat/add-helper",
      headRefOid: PR_HEAD_SHA,
      baseRefName: "main",
      isTrustedAuthor: true,
      labels: [],
      labelsTruncated: false,
      files: ["plugins/demo/skills/foo/SKILL.md"],
      filesTruncated: false,
      removalEvents: [
        {
          reason: "failed_checks",
          beforeCommitOid: PR_HEAD_SHA,
          createdAt: "2026-12-17T10:00:00Z",
        },
      ],
      ...overrides.pullRequest,
    },
  };
}

function assertIgnored(
  snapshot: MergeQueueEjectionSnapshot,
  reason: string,
  policy: MergeQueuePolicy = DEFAULT_MERGE_QUEUE_POLICY,
): void {
  const decision = classifyMergeQueueEjection(snapshot, policy);
  assert.equal(decision.kind, "ignore");
  if (decision.kind === "ignore") {
    assert.equal(decision.reason, reason);
  }
}

test("incident #22430 replay (run 50079927212) with live base-SHA queue ref routes release/plugins ejection to route-release-blocker", () => {
  const incidentSnapshot = regularSnapshot({
    workflowRun: {
      runId: 50079927212,
      headBranch: `gh-readonly-queue/main/pr-22430-${BASE_SHA}`,
      baseSha: undefined,
    },
    pullRequest: {
      number: 22430,
      headRefName: "release/plugins",
      files: [".claude-plugin/marketplace.json", "plugins/review/.claude-plugin/plugin.json"],
      removalEvents: [
        {
          reason: "failed_checks",
          beforeCommitOid: PR_HEAD_SHA,
          createdAt: "2026-12-17T08:15:00Z",
        },
      ],
    },
  });

  const decision = classifyMergeQueueEjection(incidentSnapshot, DEFAULT_MERGE_QUEUE_POLICY);
  assert.equal(decision.kind, "route-release-blocker");
  if (decision.kind === "route-release-blocker") {
    assert.equal(decision.prNumber, 22430);
    assert.equal(decision.headBranch, "release/plugins");
    assert.equal(decision.failedRunId, 50079927212);
    assert.equal(decision.failedHeadSha, MERGE_GROUP_SHA);
    assert.equal(decision.removalReason, "failed_checks");
    assert.deepEqual(decision.failingCheckNames, ["Check Plugins"]);
  }
});

test("classifies actionable regular PR merge_group failure as unblock and derives mergeGroupBaseSha from queue ref when omitted", () => {
  const decision = classifyMergeQueueEjection(
    regularSnapshot({ workflowRun: { baseSha: undefined } }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.deepEqual(decision, {
    kind: "unblock",
    prNumber: 22510,
    headBranch: "feat/add-helper",
    headSha: PR_HEAD_SHA,
    failedRunId: 50079999999,
    failedHeadSha: MERGE_GROUP_SHA,
    mergeGroupBaseSha: BASE_SHA,
    removalReason: "failed_checks",
    failingCheckNames: ["Check Plugins"],
    staleBaseSync: "merge",
    conflictAction: "escalate",
    triggerEvent: "merge_group",
  });
});

test("ignores PR still active in merge queue", () => {
  assertIgnored(regularSnapshot({ pullRequest: { isInMergeQueue: true } }), "still-in-merge-queue");
});

test("ignores non-actionable removal reasons and missing removal events", () => {
  assertIgnored(
    regularSnapshot({
      pullRequest: {
        removalEvents: [
          {
            reason: "manually_removed",
            beforeCommitOid: PR_HEAD_SHA,
            createdAt: "2026-12-17T10:00:00Z",
          },
        ],
      },
    }),
    "non-actionable-removal-reason",
  );

  assertIgnored(regularSnapshot({ pullRequest: { removalEvents: [] } }), "no-removal-event");
});

test("ignores deliberate early hold job only (Select Tests) but unblocks when another check also failed", () => {
  assertIgnored(
    regularSnapshot({
      workflowRun: {
        failedJobs: [{ name: "Select Tests", conclusion: "failure" }],
      },
    }),
    "deliberate-hold-job-only",
  );

  const mixed = classifyMergeQueueEjection(
    regularSnapshot({
      workflowRun: {
        failedJobs: [
          { name: "Select Tests", conclusion: "failure" },
          { name: "Unit Tests", conclusion: "failure" },
        ],
      },
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(mixed.kind, "unblock");
  if (mixed.kind === "unblock") {
    assert.deepEqual(mixed.failingCheckNames, ["Unit Tests"]);
  }
});

test("escalates protected files and truncated file lists for regular PRs", () => {
  const protectedPr = classifyMergeQueueEjection(
    regularSnapshot({
      pullRequest: {
        files: [
          ".github/workflows/pr-require-checks.yml",
          "config/pr-pipeline.yaml",
          "docs/conventions/pr-pipeline.yaml",
        ],
      },
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(protectedPr.kind, "escalate");
  if (protectedPr.kind === "escalate") {
    assert.equal(protectedPr.reason, "protected-files");
    assert.deepEqual(protectedPr.protectedFiles, [
      ".github/workflows/pr-require-checks.yml",
      "config/pr-pipeline.yaml",
      "docs/conventions/pr-pipeline.yaml",
    ]);
  }

  const truncPr = classifyMergeQueueEjection(
    regularSnapshot({ pullRequest: { filesTruncated: true } }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(truncPr.kind, "escalate");
  if (truncPr.kind === "escalate") {
    assert.equal(truncPr.reason, "files-truncated");
  }
});

test("routes owned sync branches even when touching protected files and ignores hold labels or stale heads", () => {
  const syncBranch = classifyMergeQueueEjection(
    regularSnapshot({
      pullRequest: {
        headRefName: "chore/standards-sync",
        files: [".github/workflows/ci.yml"],
      },
    }),
    DEFAULT_MERGE_QUEUE_POLICY,
  );
  assert.equal(syncBranch.kind, "route-release-blocker");

  assertIgnored(
    regularSnapshot({ pullRequest: { labels: ["Needs-Human"] } }),
    "hold-label-present",
  );

  assertIgnored(
    regularSnapshot({
      pullRequest: { headRefOid: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" },
    }),
    "stale-pr-head",
  );

  assertIgnored(regularSnapshot({ pullRequest: { isTrustedAuthor: false } }), "untrusted-author");
});

test("config tunability changes verdicts cleanly with zero code edits", () => {
  const disabledPolicy: MergeQueuePolicy = policyWith({
    unblock: { enabled: false },
  });
  assertIgnored(regularSnapshot(), "policy-disabled", disabledPolicy);

  const tunedPolicy = policyWith({
    ownedBranchPrefixes: ["feat/"],
    unblock: {
      staleBaseSync: "none",
      conflictAction: "resolve",
      protectedFileAction: "ignore",
    },
  });
  const nowOwned = classifyMergeQueueEjection(regularSnapshot(), tunedPolicy);
  assert.equal(nowOwned.kind, "route-release-blocker");

  const ignoreProtectedPolicy = policyWith({
    unblock: {
      staleBaseSync: "none",
      conflictAction: "resolve",
      protectedFileAction: "ignore",
    },
  });
  assertIgnored(
    regularSnapshot({ pullRequest: { files: [".github/workflows/ci.yml"] } }),
    "protected-files",
    ignoreProtectedPolicy,
  );

  const tunedUnblock = classifyMergeQueueEjection(regularSnapshot(), ignoreProtectedPolicy);
  assert.equal(tunedUnblock.kind, "unblock");
  if (tunedUnblock.kind === "unblock") {
    assert.equal(tunedUnblock.staleBaseSync, "none");
    assert.equal(tunedUnblock.conflictAction, "resolve");
  }

  assertIgnored(
    regularSnapshot({ pullRequest: { labels: ["needs-session"] } }),
    "hold-label-present",
  );

  const customEscalationPolicy = policyWith({ unblock: { escalationLabel: "custom-queue" } });
  assertIgnored(
    regularSnapshot({ pullRequest: { labels: ["needs-session"] } }),
    "hold-label-present",
    customEscalationPolicy,
  );
  assertIgnored(
    regularSnapshot({ pullRequest: { labels: ["custom-queue"] } }),
    "hold-label-present",
    customEscalationPolicy,
  );
});

test("cancelled sibling jobs do not bypass deliberate hold job filtering", () => {
  assertIgnored(
    regularSnapshot({
      workflowRun: {
        failedJobs: [
          { name: "Select Tests", conclusion: "failure" },
          { name: "Unit Tests", conclusion: "cancelled" },
          { name: "Lint", conclusion: "skipped" },
        ],
      },
    }),
    "deliberate-hold-job-only",
  );
});

test("latest removal event governs over older matching removals and detects retargeted base branches", () => {
  assertIgnored(
    regularSnapshot({
      pullRequest: {
        removalEvents: [
          {
            reason: "failed_checks",
            beforeCommitOid: PR_HEAD_SHA,
            createdAt: "2026-12-17T10:00:00Z",
          },
          {
            reason: "manually_removed",
            beforeCommitOid: PR_HEAD_SHA,
            createdAt: "2026-12-17T10:05:00Z",
          },
        ],
      },
    }),
    "non-actionable-removal-reason",
  );

  assertIgnored(
    regularSnapshot({
      pullRequest: {
        removalEvents: [
          {
            reason: "failed_checks",
            beforeCommitOid: MERGE_GROUP_SHA,
            createdAt: "2026-12-17T10:00:00Z",
          },
          {
            reason: "manually_removed",
            beforeCommitOid: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
            createdAt: "2026-12-17T10:05:00Z",
          },
        ],
      },
    }),
    "stale-pr-head",
  );

  assertIgnored(
    regularSnapshot({ pullRequest: { baseRefName: "release/v2" } }),
    "base-branch-mismatch",
  );
});

test("unblock.enabled and release-circuit-breaker.enabled govern regular vs owned branches independently", () => {
  const unblockOffPolicy = policyWith({
    unblock: { enabled: false },
    releaseCircuitBreaker: { enabled: true },
  });
  const ownedStillRoutes = classifyMergeQueueEjection(
    regularSnapshot({ pullRequest: { headRefName: "release/plugins" } }),
    unblockOffPolicy,
  );
  assert.equal(ownedStillRoutes.kind, "route-release-blocker");

  const breakerOffPolicy = policyWith({
    unblock: { enabled: true },
    releaseCircuitBreaker: { enabled: false },
  });
  assertIgnored(
    regularSnapshot({ pullRequest: { headRefName: "release/plugins" } }),
    "policy-disabled",
    breakerOffPolicy,
  );
});
