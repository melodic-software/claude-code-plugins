import { findProtectedPaths } from "../../scripts/pr-pipeline/dependabot-policy.mjs";
import type {
  ConflictActionMode,
  MergeQueuePolicy,
  StaleBaseSyncMode,
} from "./config.ts";
import { matchesOwnedBranchPrefix } from "./config.ts";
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

const FAILURE_CONCLUSIONS: ReadonlySet<string> = new Set([
  "failure",
  "timed_out",
  "action_required",
  "startup_failure",
]);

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
  readonly prHeadSha?: string | undefined;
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

export interface ClassifyEjectionOptions {
  readonly holdLabels?: readonly string[] | undefined;
  readonly findProtectedFiles?: ((files: readonly string[]) => readonly string[]) | undefined;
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

function defaultProtectedFiles(files: readonly string[]): readonly string[] {
  const matched = findProtectedPaths(files.map((path) => ({ path })));
  return Object.freeze([...matched]);
}

function normalizeSha(sha: string | null | undefined): string {
  return String(sha ?? "").trim().toLowerCase();
}

function findLatestRemoval(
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

function findMatchingHoldLabel(
  prLabels: readonly string[],
  holdLabels: readonly string[],
): string | null {
  const holdSet = new Set(holdLabels.map((label) => label.trim().toLowerCase()));
  const matched = prLabels.find((label) => holdSet.has(label.trim().toLowerCase()));
  return matched ?? null;
}

function evaluateRunAndRefEligibility(
  snapshot: MergeQueueEjectionSnapshot,
  policy: MergeQueuePolicy,
):
  | { readonly ignore: MergeQueueEjectionDecision }
  | { readonly ignore: null; readonly baseSha: string } {
  const { workflowRun, pullRequest } = snapshot;

  if (!policy.unblock.enabled && !policy.releaseCircuitBreaker.enabled) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "policy-disabled",
        "both merge-queue.unblock.enabled and merge-queue.release-circuit-breaker.enabled are false",
      ),
    };
  }
  if (workflowRun.event !== "merge_group") {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "not-merge-group",
        `workflow run event is "${workflowRun.event}"`,
      ),
    };
  }
  if (!FAILURE_CONCLUSIONS.has(workflowRun.conclusion.trim().toLowerCase())) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "non-failure-conclusion",
        `workflow run conclusion is "${workflowRun.conclusion}"`,
      ),
    };
  }

  const parsedRef = parseMergeQueueBranch(workflowRun.headBranch);
  if (!parsedRef) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "invalid-queue-ref",
        `head branch "${workflowRun.headBranch}" is not a valid gh-readonly-queue ref`,
      ),
    };
  }
  if (parsedRef.prNumber !== pullRequest.number) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "pr-number-mismatch",
        `queue ref names PR #${parsedRef.prNumber} but snapshot is PR #${pullRequest.number}`,
      ),
    };
  }
  if (pullRequest.baseRefName && pullRequest.baseRefName !== parsedRef.baseBranch) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "base-branch-mismatch",
        `queue ref targets base "${parsedRef.baseBranch}" but PR #${pullRequest.number} now targets "${pullRequest.baseRefName}"`,
      ),
    };
  }
  return { ignore: null, baseSha: workflowRun.baseSha?.trim() || parsedRef.baseSha };
}

function evaluatePullRequestEligibility(
  snapshot: MergeQueueEjectionSnapshot,
  holdLabels: readonly string[],
): MergeQueueEjectionDecision | null {
  const { workflowRun, pullRequest } = snapshot;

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
  if (
    workflowRun.prHeadSha &&
    normalizeSha(workflowRun.prHeadSha) !== normalizeSha(pullRequest.headRefOid)
  ) {
    return ignoreDecision(
      pullRequest.number,
      "stale-pr-head",
      `PR #${pullRequest.number} moved to ${pullRequest.headRefOid} after queued head ${workflowRun.prHeadSha}`,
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

function evaluateEligibility(
  snapshot: MergeQueueEjectionSnapshot,
  policy: MergeQueuePolicy,
  holdLabels: readonly string[],
): { readonly ignore: MergeQueueEjectionDecision } | { readonly ignore: null; readonly baseSha: string } {
  const runGate = evaluateRunAndRefEligibility(snapshot, policy);
  if (runGate.ignore !== null) {
    return runGate;
  }
  const prIgnore = evaluatePullRequestEligibility(snapshot, holdLabels);
  if (prIgnore !== null) {
    return { ignore: prIgnore };
  }
  return runGate;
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
  const latestRemoval = findLatestRemoval(pullRequest.removalEvents);
  if (!latestRemoval) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "no-removal-event",
        `PR #${pullRequest.number} has no RemovedFromMergeQueueEvent`,
      ),
    };
  }

  const normalizedPrHead = normalizeSha(pullRequest.headRefOid);
  const normalizedRunHead = normalizeSha(workflowRun.headSha);
  if (latestRemoval.beforeCommitOid !== null) {
    const normalizedRemovalOid = normalizeSha(latestRemoval.beforeCommitOid);
    if (
      normalizedRemovalOid !== normalizedPrHead &&
      normalizedRemovalOid !== normalizedRunHead
    ) {
      return {
        ignore: ignoreDecision(
          pullRequest.number,
          "stale-pr-head",
          `latest merge-queue removal on PR #${pullRequest.number} was for commit ${latestRemoval.beforeCommitOid}, not current head ${pullRequest.headRefOid} or run ${workflowRun.headSha}`,
        ),
      };
    }
  }

  const removalReason = latestRemoval.reason.trim().toLowerCase();
  const actionableReasons = new Set(
    policy.actionableRemovalReasons.map((reason) => reason.trim().toLowerCase()),
  );
  if (!actionableReasons.has(removalReason)) {
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "non-actionable-removal-reason",
        `merge-queue removal reason "${removalReason}" is not configured as actionable`,
      ),
    };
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
    return {
      ignore: ignoreDecision(
        pullRequest.number,
        "deliberate-hold-job-only",
        `only deliberate hold job(s) failed: ${failedJobNames.join(", ")}`,
      ),
    };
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
    readonly protectedFileMatcher: (files: readonly string[]) => readonly string[];
  },
): MergeQueueEjectionDecision | null {
  const { pullRequest } = snapshot;
  const shouldEscalate = policy.unblock.protectedFileAction === "escalate";

  if (pullRequest.filesTruncated) {
    if (shouldEscalate) {
      return Object.freeze({
        kind: "escalate",
        prNumber: pullRequest.number,
        headBranch: pullRequest.headRefName,
        headSha: pullRequest.headRefOid,
        reason: "files-truncated",
        protectedFiles: Object.freeze([]),
        failingCheckNames: context.failingCheckNames,
        removalReason: context.removalReason,
        detail: `PR #${pullRequest.number} changed files list is truncated; escalating instead of auto-unblocking`,
      });
    }
    return ignoreDecision(
      pullRequest.number,
      "files-truncated",
      `PR #${pullRequest.number} changed files list is truncated and protected-file-action is ignore`,
    );
  }

  const protectedFiles = Object.freeze([...context.protectedFileMatcher(pullRequest.files)]);
  if (protectedFiles.length === 0) {
    return null;
  }
  if (shouldEscalate) {
    return Object.freeze({
      kind: "escalate",
      prNumber: pullRequest.number,
      headBranch: pullRequest.headRefName,
      headSha: pullRequest.headRefOid,
      reason: "protected-files",
      protectedFiles,
      failingCheckNames: context.failingCheckNames,
      removalReason: context.removalReason,
      detail: `PR #${pullRequest.number} touches protected file(s): ${protectedFiles.join(", ")}`,
    });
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
  options: ClassifyEjectionOptions = {},
): MergeQueueEjectionDecision {
  const holdLabels = options.holdLabels ?? resolveDefaultHoldLabels(policy);
  const protectedFileMatcher = options.findProtectedFiles ?? defaultProtectedFiles;

  const gate = evaluateEligibility(snapshot, policy, holdLabels);
  if (gate.ignore !== null) {
    return gate.ignore;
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
    protectedFileMatcher,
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
