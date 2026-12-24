import type { MergeQueuePolicy } from "../merge-queue/config.ts";
import { actionableReasonSet } from "../merge-queue/config.ts";

type ReleasePrCiState = "success" | "pending" | "failure" | "none";

export interface ReleaseEjectionRecord {
  readonly reason: string;
  readonly beforeCommitOid: string | null;
  readonly createdAt: string;
  readonly failingChecks?: readonly string[] | undefined;
  readonly onCurrentHead?: boolean | undefined;
}

export interface ActiveReleaseBlocker {
  readonly issueNumber: number;
  readonly trippedBaseSha: string;
  readonly trippedHeadSha: string;
}

export interface ReleasePrCircuitSnapshot {
  readonly prNumber: number;
  readonly headSha: string;
  readonly baseSha: string;
  readonly currentMainSha: string;
  readonly isInMergeQueue: boolean;
  readonly hasHoldLabel: boolean;
  readonly mergeable: string;
  readonly prCiState: ReleasePrCiState;
  readonly mainTouchedReleaseFiles: boolean;
  readonly rebuildsOnCurrentBase: number;
  readonly ejectionsOnHead: readonly ReleaseEjectionRecord[];
  readonly sameCheckFailureCount?: number | undefined;
  readonly activeBlocker?: ActiveReleaseBlocker | null | undefined;
}

type TripBlockerReason =
  | "ejection-threshold-reached"
  | "same-check-failure-threshold-reached"
  | "pr-ci-failure-at-tip"
  | "rebuild-budget-exhausted";

type RebuildReason =
  | "merge-conflict"
  | "main-touched-release-files"
  | "pr-ci-failure-behind-main"
  | "ejected-behind-main";

type HoldReason =
  | "already-in-merge-queue"
  | "hold-label-present"
  | "blocker-active-for-base"
  | "auto-resume-disabled"
  | "ci-pending"
  | "ci-failed-awaiting-fix"
  | "ci-not-started";

export type ReleaseCircuitBreakerDecision =
  | {
      readonly action: "enqueue";
      readonly reason: "checks-green" | "retry-after-ejection";
      readonly prNumber: number;
      readonly headSha: string;
      readonly baseSha: string;
      readonly actionableEjectionCount: number;
      readonly detail: string;
    }
  | {
      readonly action: "rebuild";
      readonly reason: RebuildReason;
      readonly prNumber: number;
      readonly headSha: string;
      readonly targetBaseSha: string;
      readonly rebuildsOnCurrentBase: number;
      readonly detail: string;
    }
  | {
      readonly action: "trip-blocker";
      readonly reason: TripBlockerReason;
      readonly prNumber: number;
      readonly headSha: string;
      readonly trippedBaseSha: string;
      readonly actionableEjectionCount: number;
      readonly repeatedFailingChecks: readonly string[];
      readonly fileBlockerIssue: boolean;
      readonly detail: string;
    }
  | {
      readonly action: "hold-waiting-for-main";
      readonly reason: HoldReason;
      readonly prNumber: number;
      readonly headSha: string;
      readonly currentMainSha: string;
      readonly blockerIssueNumber: number | null;
      readonly detail: string;
    }
  | {
      readonly action: "resume";
      readonly reason: "main-advanced";
      readonly prNumber: number;
      readonly headSha: string;
      readonly previousBaseSha: string;
      readonly newMainSha: string;
      readonly blockerIssueNumber: number;
      readonly shouldRebuild: boolean;
      readonly detail: string;
    };

interface EjectionMetrics {
  readonly actionableCount: number;
  readonly maxSameCheckFailures: number;
  readonly repeatedFailingChecks: readonly string[];
}

function normalizeSha(sha: string | null | undefined): string {
  return String(sha ?? "")
    .trim()
    .toLowerCase();
}

function countFailingChecks(
  records: readonly ReleaseEjectionRecord[],
): Map<string, { readonly display: string; count: number }> {
  const checkCounts = new Map<string, { readonly display: string; count: number }>();
  for (const record of records) {
    const seenInEvent = new Set<string>();
    for (const rawName of record.failingChecks ?? []) {
      const display = rawName.trim();
      const key = display.toLowerCase();
      if (!display || seenInEvent.has(key)) {
        continue;
      }
      seenInEvent.add(key);
      const entry = checkCounts.get(key);
      if (entry) {
        entry.count += 1;
      } else {
        checkCounts.set(key, { display, count: 1 });
      }
    }
  }
  return checkCounts;
}

export function selectActionableEjections(
  input: Pick<ReleasePrCircuitSnapshot, "headSha" | "ejectionsOnHead">,
  policy: MergeQueuePolicy,
): readonly ReleaseEjectionRecord[] {
  const actionableReasons = actionableReasonSet(policy);
  const normalizedHead = input.headSha.trim().toLowerCase();
  return input.ejectionsOnHead.filter((record) => {
    const matchesHead =
      record.beforeCommitOid === null ||
      Boolean(record.onCurrentHead) ||
      record.beforeCommitOid.trim().toLowerCase() === normalizedHead;
    return matchesHead && actionableReasons.has(record.reason.trim().toLowerCase());
  });
}

function summarizeActionableEjections(
  snapshot: ReleasePrCircuitSnapshot,
  policy: MergeQueuePolicy,
): EjectionMetrics {
  const matching = selectActionableEjections(snapshot, policy);
  const checkCounts = countFailingChecks(matching);
  let maxObserved = 0;
  for (const entry of checkCounts.values()) {
    if (entry.count > maxObserved) {
      maxObserved = entry.count;
    }
  }

  const threshold = policy.releaseCircuitBreaker.tripAfterSameCheckFailures;
  const repeatedFailingChecks = [...checkCounts.values()]
    .filter((entry) => entry.count >= threshold)
    .map((entry) => entry.display);

  return {
    actionableCount: matching.length,
    maxSameCheckFailures: Math.max(snapshot.sameCheckFailureCount ?? 0, maxObserved),
    repeatedFailingChecks: Object.freeze(repeatedFailingChecks),
  };
}

function determineRebuildReason(
  snapshot: ReleasePrCircuitSnapshot,
  actionableEjectionCount: number,
  isBehindMain: boolean,
): RebuildReason | null {
  if (snapshot.mergeable.toUpperCase() === "CONFLICTING") {
    return "merge-conflict";
  }
  if (snapshot.mainTouchedReleaseFiles && isBehindMain) {
    return "main-touched-release-files";
  }
  if (snapshot.prCiState === "failure" && isBehindMain) {
    return "pr-ci-failure-behind-main";
  }
  if (actionableEjectionCount > 0 && isBehindMain) {
    return "ejected-behind-main";
  }
  return null;
}

function holdDecision(
  snapshot: ReleasePrCircuitSnapshot,
  reason: HoldReason,
  blockerIssueNumber: number | null,
  detail: string,
): ReleaseCircuitBreakerDecision {
  return Object.freeze({
    action: "hold-waiting-for-main",
    reason,
    prNumber: snapshot.prNumber,
    headSha: snapshot.headSha,
    currentMainSha: snapshot.currentMainSha,
    blockerIssueNumber,
    detail,
  });
}

function evaluateTripCondition(
  snapshot: ReleasePrCircuitSnapshot,
  policy: MergeQueuePolicy,
  metrics: EjectionMetrics,
  rebuildReason: RebuildReason | null,
  isBehindMain: boolean,
): ReleaseCircuitBreakerDecision | null {
  const cb = policy.releaseCircuitBreaker;
  if (!cb.enabled) {
    return null;
  }

  let tripReason: TripBlockerReason | null = null;
  let detail = "";

  if (rebuildReason !== null && snapshot.rebuildsOnCurrentBase >= cb.maxRebuildsPerBase) {
    tripReason = "rebuild-budget-exhausted";
    detail = `release PR #${snapshot.prNumber} needs rebuild (${rebuildReason}) but already used ${snapshot.rebuildsOnCurrentBase}/${cb.maxRebuildsPerBase} rebuild(s) on base ${snapshot.currentMainSha.slice(0, 12)}`;
  } else if (isBehindMain && rebuildReason !== null) {
    return null;
  } else if (metrics.actionableCount >= cb.tripAfterEjections) {
    tripReason = "ejection-threshold-reached";
    detail = `release PR #${snapshot.prNumber} reached ${metrics.actionableCount} actionable merge-queue ejection(s) on head ${snapshot.headSha.slice(0, 12)} (threshold ${cb.tripAfterEjections})`;
  } else if (metrics.maxSameCheckFailures >= cb.tripAfterSameCheckFailures) {
    tripReason = "same-check-failure-threshold-reached";
    const checksText =
      metrics.repeatedFailingChecks.length > 0
        ? ` (${metrics.repeatedFailingChecks.join(", ")})`
        : "";
    detail = `release PR #${snapshot.prNumber} repeated the same failing check ${metrics.maxSameCheckFailures} time(s)${checksText} (threshold ${cb.tripAfterSameCheckFailures})`;
  } else if (cb.tripOnPrCiFailureAtTip && snapshot.prCiState === "failure" && !isBehindMain) {
    tripReason = "pr-ci-failure-at-tip";
    detail = `release PR #${snapshot.prNumber} failed PR CI while already built at main tip ${snapshot.currentMainSha.slice(0, 12)}`;
  }

  if (tripReason === null) {
    return null;
  }

  return Object.freeze({
    action: "trip-blocker",
    reason: tripReason,
    prNumber: snapshot.prNumber,
    headSha: snapshot.headSha,
    trippedBaseSha: snapshot.currentMainSha,
    actionableEjectionCount: metrics.actionableCount,
    repeatedFailingChecks: metrics.repeatedFailingChecks,
    fileBlockerIssue: cb.blockerIssue.enabled,
    detail,
  });
}

function isBuiltBehindMain(snapshot: ReleasePrCircuitSnapshot): boolean {
  const base = normalizeSha(snapshot.baseSha);
  const main = normalizeSha(snapshot.currentMainSha);
  return base.length > 0 && main.length > 0 && base !== main;
}

function evaluateActiveBlocker(
  snapshot: ReleasePrCircuitSnapshot,
  cb: MergeQueuePolicy["releaseCircuitBreaker"],
): ReleaseCircuitBreakerDecision | null {
  if (!cb.enabled || !snapshot.activeBlocker) {
    return null;
  }
  const { issueNumber, trippedBaseSha } = snapshot.activeBlocker;
  const mainAdvanced = normalizeSha(snapshot.currentMainSha) !== normalizeSha(trippedBaseSha);
  if (!mainAdvanced) {
    return holdDecision(
      snapshot,
      "blocker-active-for-base",
      issueNumber,
      `blocker #${issueNumber} is open for base ${trippedBaseSha.slice(0, 12)}; waiting for main to advance`,
    );
  }
  if (!cb.autoResumeOnMainAdvance) {
    return holdDecision(
      snapshot,
      "auto-resume-disabled",
      issueNumber,
      `blocker #${issueNumber} remains active and auto-resume-on-main-advance is false`,
    );
  }
  if (!isBuiltBehindMain(snapshot)) {
    return null;
  }
  return Object.freeze({
    action: "resume",
    reason: "main-advanced",
    prNumber: snapshot.prNumber,
    headSha: snapshot.headSha,
    previousBaseSha: trippedBaseSha,
    newMainSha: snapshot.currentMainSha,
    blockerIssueNumber: issueNumber,
    shouldRebuild: true,
    detail: `main advanced from ${trippedBaseSha.slice(0, 12)} to ${snapshot.currentMainSha.slice(0, 12)}; resuming release PR #${snapshot.prNumber} after blocker #${issueNumber}`,
  });
}

function evaluateCiReadiness(
  snapshot: ReleasePrCircuitSnapshot,
  metrics: EjectionMetrics,
): ReleaseCircuitBreakerDecision {
  if (snapshot.prCiState === "pending") {
    return holdDecision(
      snapshot,
      "ci-pending",
      null,
      `release PR #${snapshot.prNumber} CI is still pending`,
    );
  }
  if (snapshot.prCiState === "failure") {
    return holdDecision(
      snapshot,
      "ci-failed-awaiting-fix",
      null,
      `release PR #${snapshot.prNumber} CI failed at main tip while trip-on-pr-ci-failure-at-tip is disabled`,
    );
  }
  if (snapshot.prCiState === "none") {
    return holdDecision(
      snapshot,
      "ci-not-started",
      null,
      `release PR #${snapshot.prNumber} CI has not reported yet`,
    );
  }
  return Object.freeze({
    action: "enqueue",
    reason: metrics.actionableCount > 0 ? "retry-after-ejection" : "checks-green",
    prNumber: snapshot.prNumber,
    headSha: snapshot.headSha,
    baseSha: snapshot.baseSha,
    actionableEjectionCount: metrics.actionableCount,
    detail: `release PR #${snapshot.prNumber} checks are green at ${snapshot.headSha.slice(0, 12)}; safe to enqueue`,
  });
}

export function evaluateQueueHoldAndBlocker(
  snapshot: ReleasePrCircuitSnapshot,
  policy: MergeQueuePolicy,
): ReleaseCircuitBreakerDecision | null {
  if (snapshot.isInMergeQueue) {
    return holdDecision(
      snapshot,
      "already-in-merge-queue",
      snapshot.activeBlocker?.issueNumber ?? null,
      `release PR #${snapshot.prNumber} is already in the merge queue`,
    );
  }

  if (snapshot.hasHoldLabel) {
    return holdDecision(
      snapshot,
      "hold-label-present",
      snapshot.activeBlocker?.issueNumber ?? null,
      `release PR #${snapshot.prNumber} carries a hold label`,
    );
  }

  return evaluateActiveBlocker(snapshot, policy.releaseCircuitBreaker);
}

export function evaluateReleaseCircuitBreaker(
  snapshot: ReleasePrCircuitSnapshot,
  policy: MergeQueuePolicy,
): ReleaseCircuitBreakerDecision {
  const earlyDecision = evaluateQueueHoldAndBlocker(snapshot, policy);
  if (earlyDecision !== null) {
    return earlyDecision;
  }

  const isBehindMain = isBuiltBehindMain(snapshot);
  const metrics = summarizeActionableEjections(snapshot, policy);
  const rebuildReason = determineRebuildReason(snapshot, metrics.actionableCount, isBehindMain);
  const tripDecision = evaluateTripCondition(
    snapshot,
    policy,
    metrics,
    rebuildReason,
    isBehindMain,
  );
  if (tripDecision !== null) {
    return tripDecision;
  }

  if (rebuildReason !== null) {
    return Object.freeze({
      action: "rebuild",
      reason: rebuildReason,
      prNumber: snapshot.prNumber,
      headSha: snapshot.headSha,
      targetBaseSha: snapshot.currentMainSha,
      rebuildsOnCurrentBase: snapshot.rebuildsOnCurrentBase,
      detail: `rebuilding release PR #${snapshot.prNumber} onto ${snapshot.currentMainSha.slice(0, 12)} (${rebuildReason})`,
    });
  }

  return evaluateCiReadiness(snapshot, metrics);
}
