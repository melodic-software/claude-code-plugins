import { findProtectedPaths } from "../../scripts/pr-pipeline/dependabot-policy.mjs";
import type {
  ConflictActionMode,
  MergeQueuePolicy,
  StaleBaseSyncMode,
} from "./config.ts";
import { FAILURE_CONCLUSIONS, actionableReasonSet, matchesOwnedBranchPrefix } from "./config.ts";
import type { ParsedMergeQueueRef } from "./queue-ref.ts";
import { parseMergeQueueBranch } from "./queue-ref.ts";

const DEFAULT_HOLD_LABELS: readonly string[] = Object.freeze([
  "needs-human",
  "needs-owner-decision",
  "needs-session",
  "security: outside-actor",
  "do-not-merge",
  "wip",
]);

export function resolveDefaultHoldLabels(policy: MergeQueuePolicy): readonly string[] {
  const configured = policy.unblock.escalationLabel.trim();
  if (
    !configured ||
    DEFAULT_HOLD_LABELS.some((label) => label.toLowerCase() === configured.toLowerCase())
  ) {
    return DEFAULT_HOLD_LABELS;
  }
  return Object.freeze([...DEFAULT_HOLD_LABELS, configured]);
}

export interface FailedJobSummary {
  readonly name: string;
  readonly conclusion: string;
}

export interface MergeQueueRemovalEvent {
  readonly reason: string;
  readonly beforeCommitOid: string | null;
  readonly createdAt: string;
}

interface MergeQueueWorkflowRunSnapshot {
  readonly runId: number;
  readonly event: string;
  readonly conclusion: string;
  readonly headBranch: string;
  readonly headSha: string;
  readonly baseSha?: string | undefined;
  readonly failedJobs: readonly FailedJobSummary[];
  readonly jobsTruncated?: boolean | undefined;
}

interface MergeQueuePullRequestSnapshot {
  readonly number: number;
  readonly state: string;
  readonly isDraft: boolean;
  readonly isCrossRepository: boolean;
  readonly isInMergeQueue: boolean;
  readonly headRefName: string;
  readonly headRefOid: string;
  readonly baseRefName: string;
  readonly isTrustedAuthor: boolean;
  readonly labels: readonly string[];
  readonly labelsTruncated: boolean;
  readonly files: readonly string[];
  readonly filesTruncated: boolean;
  readonly removalEvents: readonly MergeQueueRemovalEvent[];
}

export interface MergeQueueEjectionSnapshot {
  readonly workflowRun: MergeQueueWorkflowRunSnapshot;
  readonly pullRequest: MergeQueuePullRequestSnapshot;
}

type IgnoreReason =
  | "policy-disabled"
  | "not-merge-group"
  | "non-failure-conclusion"
  | "invalid-queue-ref"
  | "pr-number-mismatch"
  | "base-branch-mismatch"
  | "pr-not-open"
  | "pr-is-draft"
  | "pr-is-fork"
  | "still-in-merge-queue"
  | "stale-pr-head"
  | "labels-truncated"
  | "hold-label-present"
  | "no-removal-event"
  | "non-actionable-removal-reason"
  | "deliberate-hold-job-only"
  | "untrusted-author"
  | "files-truncated"
  | "protected-files";

export type EscalateReason = "protected-files" | "files-truncated";

export type MergeQueueEjectionDecision =
  | {
      readonly kind: "ignore";
      readonly reason: IgnoreReason;
      readonly prNumber: number;
      readonly detail: string;
    }
  | {
      readonly kind: "unblock";
      readonly prNumber: number;
      readonly headBranch: string;
      readonly headSha: string;
      readonly failedRunId: number;
      readonly failedHeadSha: string;
      readonly mergeGroupBaseSha: string;
      readonly removalReason: string;
      readonly failingCheckNames: readonly string[];
      readonly staleBaseSync: StaleBaseSyncMode;
      readonly conflictAction: ConflictActionMode;
      readonly triggerEvent: "merge_group";
    }
  | {
      readonly kind: "route-release-blocker";
      readonly prNumber: number;
      readonly headBranch: string;
      readonly headSha: string;
      readonly failedRunId: number;
      readonly failedHeadSha: string;
      readonly removalReason: string;
      readonly failingCheckNames: readonly string[];
      readonly detail: string;
    }
  | {
      readonly kind: "escalate";
      readonly prNumber: number;
      readonly headBranch: string;
      readonly headSha: string;
      readonly reason: EscalateReason;
      readonly protectedFiles: readonly string[];
      readonly failingCheckNames: readonly string[];
      readonly removalReason: string;
      readonly detail: string;
    };

function ignoreDecision(
  prNumber: number,
  reason: IgnoreReason,
  detail: string,
): MergeQueueEjectionDecision {
  return Object.freeze({ kind: "ignore", reason, prNumber, detail });
}

function protectedPathsIn(files: readonly string[]): readonly string[] {
  const matched = findProtectedPaths(files.map((path) => ({ path })));
  return Object.freeze([...matched]);
}

function normalizeSha(sha: string | null | undefined): string {
  return String(sha ?? "").trim().toLowerCase();
}

export function findLatestRemoval(
  events: readonly MergeQueueRemovalEvent[],
): MergeQueueRemovalEvent | null {
  if (events.length === 0) {
    return null;
  }
  let latest = events[0];
  let latestTime = Date.parse(latest.createdAt);
  for (let index = 1; index < events.length; index += 1) {
    const candidate = events[index];
    const candidateTime = Date.parse(candidate.createdAt);
    const candidateIsNewer =
      Number.isNaN(latestTime) || (!Number.isNaN(candidateTime) && candidateTime >= latestTime);
    if (candidateIsNewer) {
      latest = candidate;
      latestTime = candidateTime;
    }
  }
  return latest;
}

export function findMatchingHoldLabel(
  prLabels: readonly string[],
  holdLabels: readonly string[],
): string | null {
  const holdSet = new Set(holdLabels.map((label) => label.trim().toLowerCase()));
  const matched = prLabels.find((label) => holdSet.has(label.trim().toLowerCase()));
  return matched ?? null;
}

type MergeGroupRunCheck =
  | {
      readonly ignore: {
        readonly reason: "not-merge-group" | "non-failure-conclusion" | "invalid-queue-ref";
        readonly detail: string;
      };
    }
  | { readonly ignore: null; readonly ref: ParsedMergeQueueRef };

export function checkMergeGroupRun(
  run: Pick<MergeQueueWorkflowRunSnapshot, "event" | "conclusion" | "headBranch">,
): MergeGroupRunCheck {
  if (run.event !== "merge_group") {
    return {
      ignore: { reason: "not-merge-group", detail: `workflow run event is "${run.event}"` },
    };
  }
  if (!FAILURE_CONCLUSIONS.has(run.conclusion.trim().toLowerCase())) {
    return {
      ignore: {
        reason: "non-failure-conclusion",
        detail: `workflow run conclusion is "${run.conclusion}"`,
      },
    };
  }
  const ref = parseMergeQueueBranch(run.headBranch);
  if (!ref) {
    return {
      ignore: {
        reason: "invalid-queue-ref",
        detail: `head branch "${run.headBranch}" is not a valid gh-readonly-queue ref`,
      },
    };
  }
  return { ignore: null, ref };
}

function evaluateRunAndRefEligibility(
  snapshot: MergeQueueEjectionSnapshot,
  policy: MergeQueuePolicy,
):
  | { readonly ignore: MergeQueueEjectionDecision }
  | { readonly ignore: null; readonly baseSha: string } {
  const { workflowRun, pullRequest } = snapshot;
  const ignore = (reason: IgnoreReason, detail: string) => ({
    ignore: ignoreDecision(pullRequest.number, reason, detail),
  });

  if (!policy.unblock.enabled && !policy.releaseCircuitBreaker.enabled) {
    return ignore(
      "policy-disabled",
      "both merge-queue.unblock.enabled and merge-queue.release-circuit-breaker.enabled are false",
    );
  }
  const run = checkMergeGroupRun(workflowRun);
  if (run.ignore !== null) {
    return ignore(run.ignore.reason, run.ignore.detail);
  }
  const { ref } = run;
  if (ref.prNumber !== pullRequest.number) {
    return ignore(
      "pr-number-mismatch",
      `queue ref names PR #${ref.prNumber} but snapshot is PR #${pullRequest.number}`,
    );
  }
  if (pullRequest.baseRefName && pullRequest.baseRefName !== ref.baseBranch) {
    return ignore(
      "base-branch-mismatch",
      `queue ref targets base "${ref.baseBranch}" but PR #${pullRequest.number} now targets "${pullRequest.baseRefName}"`,
    );
  }
  return { ignore: null, baseSha: workflowRun.baseSha?.trim() || ref.baseSha };
}

function evaluatePullRequestEligibility(
  snapshot: MergeQueueEjectionSnapshot,
  holdLabels: readonly string[],
): MergeQueueEjectionDecision | null {
  const { pullRequest } = snapshot;

  if (pullRequest.state.toUpperCase() !== "OPEN") {
    return ignoreDecision(
      pullRequest.number,
      "pr-not-open",
      `PR #${pullRequest.number} state is ${pullRequest.state}`,
    );
  }
  if (pullRequest.isDraft) {
    return ignoreDecision(pullRequest.number, "pr-is-draft", `PR #${pullRequest.number} is draft`);
  }
  if (pullRequest.isCrossRepository) {
    return ignoreDecision(
      pullRequest.number,
      "pr-is-fork",
      `PR #${pullRequest.number} is from a fork`,
    );
  }
  if (pullRequest.isInMergeQueue) {
    return ignoreDecision(
      pullRequest.number,
      "still-in-merge-queue",
      `PR #${pullRequest.number} is currently active in the merge queue`,
    );
  }
  if (pullRequest.labelsTruncated) {
    return ignoreDecision(
      pullRequest.number,
      "labels-truncated",
      `PR #${pullRequest.number} labels list was truncated`,
    );
  }
  const matchedHold = findMatchingHoldLabel(pullRequest.labels, holdLabels);
  if (matchedHold !== null) {
    return ignoreDecision(
      pullRequest.number,
      "hold-label-present",
      `PR #${pullRequest.number} carries hold label "${matchedHold}"`,
    );
  }
  return null;
}

function evaluateRemovalAndFailedJobs(
  snapshot: MergeQueueEjectionSnapshot,
  policy: MergeQueuePolicy,
):
  | { readonly ignore: MergeQueueEjectionDecision }
  | {
      readonly ignore: null;
      readonly removalReason: string;
      readonly failingCheckNames: readonly string[];
    } {
  const { workflowRun, pullRequest } = snapshot;
  const ignore = (reason: IgnoreReason, detail: string) => ({
    ignore: ignoreDecision(pullRequest.number, reason, detail),
  });
  const latestRemoval = findLatestRemoval(pullRequest.removalEvents);
  if (!latestRemoval) {
    return ignore(
      "no-removal-event",
      `PR #${pullRequest.number} has no RemovedFromMergeQueueEvent`,
    );
  }

  const normalizedPrHead = normalizeSha(pullRequest.headRefOid);
  const normalizedRunHead = normalizeSha(workflowRun.headSha);
  if (latestRemoval.beforeCommitOid !== null) {
    const normalizedRemovalOid = normalizeSha(latestRemoval.beforeCommitOid);
    if (
      normalizedRemovalOid !== normalizedPrHead &&
      normalizedRemovalOid !== normalizedRunHead
    ) {
      return ignore(
        "stale-pr-head",
        `latest merge-queue removal on PR #${pullRequest.number} was for commit ${latestRemoval.beforeCommitOid}, not current head ${pullRequest.headRefOid} or run ${workflowRun.headSha}`,
      );
    }
  }

  const removalReason = latestRemoval.reason.trim().toLowerCase();
  const actionableReasons = actionableReasonSet(policy);
  if (!actionableReasons.has(removalReason)) {
    return ignore(
      "non-actionable-removal-reason",
      `merge-queue removal reason "${removalReason}" is not configured as actionable`,
    );
  }

  const holdJobSet = new Set(
    policy.unblock.nonActionableHoldJobs.map((jobName) => jobName.trim().toLowerCase()),
  );
  const failedJobNames = workflowRun.failedJobs
    .filter((job) => FAILURE_CONCLUSIONS.has(job.conclusion.trim().toLowerCase()))
    .map((job) => job.name.trim())
    .filter((name) => name.length > 0);
  const actionableFailedJobs = failedJobNames.filter(
    (name) => !holdJobSet.has(name.toLowerCase()),
  );
  if (
    !workflowRun.jobsTruncated &&
    failedJobNames.length > 0 &&
    actionableFailedJobs.length === 0
  ) {
    return ignore(
      "deliberate-hold-job-only",
      `only deliberate hold job(s) failed: ${failedJobNames.join(", ")}`,
    );
  }

  return {
    ignore: null,
    removalReason,
    failingCheckNames: Object.freeze([...new Set(actionableFailedJobs)]),
  };
}

function resolveProtectedFileDecision(
  snapshot: MergeQueueEjectionSnapshot,
  policy: MergeQueuePolicy,
  context: {
    readonly removalReason: string;
    readonly failingCheckNames: readonly string[];
  },
): MergeQueueEjectionDecision | null {
  const { pullRequest } = snapshot;
  const shouldEscalate = policy.unblock.protectedFileAction === "escalate";
  const escalate = (
    reason: EscalateReason,
    protectedFiles: readonly string[],
    detail: string,
  ): MergeQueueEjectionDecision =>
    Object.freeze({
      kind: "escalate",
      prNumber: pullRequest.number,
      headBranch: pullRequest.headRefName,
      headSha: pullRequest.headRefOid,
      reason,
      protectedFiles,
      failingCheckNames: context.failingCheckNames,
      removalReason: context.removalReason,
      detail,
    });

  if (pullRequest.filesTruncated) {
    if (shouldEscalate) {
      return escalate(
        "files-truncated",
        Object.freeze([]),
        `PR #${pullRequest.number} changed files list is truncated; escalating instead of auto-unblocking`,
      );
    }
    return ignoreDecision(
      pullRequest.number,
      "files-truncated",
      `PR #${pullRequest.number} changed files list is truncated and protected-file-action is ignore`,
    );
  }

  const protectedFiles = protectedPathsIn(pullRequest.files);
  if (protectedFiles.length === 0) {
    return null;
  }
  if (shouldEscalate) {
    return escalate(
      "protected-files",
      protectedFiles,
      `PR #${pullRequest.number} touches protected file(s): ${protectedFiles.join(", ")}`,
    );
  }
  return ignoreDecision(
    pullRequest.number,
    "protected-files",
    `PR #${pullRequest.number} touches protected file(s) and protected-file-action is ignore`,
  );
}

export function classifyMergeQueueEjection(
  snapshot: MergeQueueEjectionSnapshot,
  policy: MergeQueuePolicy,
): MergeQueueEjectionDecision {
  const gate = evaluateRunAndRefEligibility(snapshot, policy);
  if (gate.ignore !== null) {
    return gate.ignore;
  }
  const prIgnore = evaluatePullRequestEligibility(snapshot, resolveDefaultHoldLabels(policy));
  if (prIgnore !== null) {
    return prIgnore;
  }

  const removal = evaluateRemovalAndFailedJobs(snapshot, policy);
  if (removal.ignore !== null) {
    return removal.ignore;
  }

  const { workflowRun, pullRequest } = snapshot;
  const { removalReason, failingCheckNames } = removal;

  if (matchesOwnedBranchPrefix(pullRequest.headRefName, policy.ownedBranchPrefixes)) {
    if (!policy.releaseCircuitBreaker.enabled) {
      return ignoreDecision(
        pullRequest.number,
        "policy-disabled",
        "merge-queue.release-circuit-breaker.enabled is false",
      );
    }
    return Object.freeze({
      kind: "route-release-blocker",
      prNumber: pullRequest.number,
      headBranch: pullRequest.headRefName,
      headSha: pullRequest.headRefOid,
      failedRunId: workflowRun.runId,
      failedHeadSha: workflowRun.headSha,
      removalReason,
      failingCheckNames,
      detail: `owned branch "${pullRequest.headRefName}" was ejected (${removalReason}); route to release blocker flow`,
    });
  }

  if (!policy.unblock.enabled) {
    return ignoreDecision(
      pullRequest.number,
      "policy-disabled",
      "merge-queue.unblock.enabled is false",
    );
  }

  if (!pullRequest.isTrustedAuthor) {
    return ignoreDecision(
      pullRequest.number,
      "untrusted-author",
      `PR #${pullRequest.number} author is not trusted for auto-unblock`,
    );
  }

  const protectedDecision = resolveProtectedFileDecision(snapshot, policy, {
    removalReason,
    failingCheckNames,
  });
  if (protectedDecision !== null) {
    return protectedDecision;
  }

  return Object.freeze({
    kind: "unblock",
    prNumber: pullRequest.number,
    headBranch: pullRequest.headRefName,
    headSha: pullRequest.headRefOid,
    failedRunId: workflowRun.runId,
    failedHeadSha: workflowRun.headSha,
    mergeGroupBaseSha: gate.baseSha,
    removalReason,
    failingCheckNames,
    staleBaseSync: policy.unblock.staleBaseSync,
    conflictAction: policy.unblock.conflictAction,
    triggerEvent: "merge_group",
  });
}
