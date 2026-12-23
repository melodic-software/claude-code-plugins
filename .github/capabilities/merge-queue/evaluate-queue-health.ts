import { findMatchingHoldLabel, resolveDefaultHoldLabels } from "./classify-ejection.ts";
import type { MergeQueuePolicy } from "./config.ts";
import { actionableReasonSet, matchesOwnedBranchPrefix } from "./config.ts";

const MS_PER_MINUTE = 60_000;
const MS_PER_HOUR = 3_600_000;

export interface OpenReleasePrHealth {
  readonly number: number;
  readonly headRefName: string;
  readonly headSha: string;
  readonly createdAt: string;
  readonly updatedAt: string;
  readonly isInMergeQueue: boolean;
  readonly mergeable?: string | null | undefined;
  readonly labels: readonly string[];
  readonly labelsTruncated?: boolean | undefined;
  readonly ejectionCountOnHead?: number | undefined;
  readonly lastRemovalReason?: string | null | undefined;
}

export interface UnconsumedFragmentHealth {
  readonly path: string;
  readonly createdAt: string;
}

export interface StrandedPrCandidate {
  readonly number: number;
  readonly headRefName: string;
  readonly headSha: string;
  readonly isInMergeQueue: boolean;
  readonly isDraft: boolean;
  readonly isCrossRepository?: boolean | undefined;
  readonly isTrustedAuthor: boolean;
  readonly mergeable?: string | null | undefined;
  readonly labels: readonly string[];
  readonly labelsTruncated?: boolean | undefined;
  readonly lastRemovedAt: string;
  readonly lastRemovalReason: string;
  readonly hasRecentUnblockAttempt?: boolean | undefined;
}

export interface WatchdogHealthInput {
  readonly openReleasePr: OpenReleasePrHealth | null;
  readonly oldestUnconsumedFragment: UnconsumedFragmentHealth | null;
  readonly ejectedRegularPrs: readonly StrandedPrCandidate[];
}

export interface FileBlockerIssueIntent {
  readonly kind: "FileBlockerIssue";
  readonly cause: "stale-release-pr" | "stale-unconsumed-fragment";
  readonly dedupeKey: string;
  readonly title: string;
  readonly summary: string;
  readonly prNumber?: number;
  readonly fragmentPath?: string;
  readonly ageHours: number;
  readonly thresholdHours: number;
}

export interface EscalateStrandedPrIntent {
  readonly kind: "EscalateStrandedPr";
  readonly prNumber: number;
  readonly headRefName: string;
  readonly headSha: string;
  readonly removalReason: string;
  readonly strandedMinutes: number;
  readonly graceMinutes: number;
  readonly detail: string;
}

type WatchdogIntent = FileBlockerIssueIntent | EscalateStrandedPrIntent;

interface WatchdogSkipRecord {
  readonly subject: string;
  readonly reason: string;
}

export interface WatchdogEvaluation {
  readonly enabled: boolean;
  readonly evaluatedAt: string;
  readonly intents: readonly WatchdogIntent[];
  readonly skipped: readonly WatchdogSkipRecord[];
}

const DEFAULT_RELEASE_HOLD_LABELS: readonly string[] = Object.freeze(["do-not-merge"]);

function elapsedMs(isoTimestamp: string, now: Date): number | null {
  const nowMs = now.getTime();
  const parsed = Date.parse(isoTimestamp);
  if (Number.isNaN(nowMs) || Number.isNaN(parsed)) {
    return null;
  }
  return Math.max(0, nowMs - parsed);
}

function roundOneDecimal(value: number): number {
  return Math.round(value * 10) / 10;
}

interface EvaluationContext {
  readonly policy: MergeQueuePolicy;
  readonly now: Date;
  readonly holdLabels: readonly string[];
  readonly actionableReasons: ReadonlySet<string>;
}

function staleAgeHours(
  createdAt: string,
  thresholdHours: number,
  ctx: EvaluationContext,
): number | string {
  const ageMs = elapsedMs(createdAt, ctx.now);
  if (ageMs === null) {
    return "invalid-timestamp";
  }
  if (ageMs < thresholdHours * MS_PER_HOUR) {
    return "within-age-threshold";
  }
  if (!ctx.policy.releaseCircuitBreaker.blockerIssue.enabled) {
    return "blocker-issue-disabled";
  }
  return roundOneDecimal(ageMs / MS_PER_HOUR);
}

function evaluateReleasePr(
  openReleasePr: OpenReleasePrHealth,
  ctx: EvaluationContext,
): WatchdogIntent | string {
  if (openReleasePr.isInMergeQueue) {
    return "still-in-merge-queue";
  }
  if (openReleasePr.labelsTruncated) {
    return "labels-truncated";
  }
  if (findMatchingHoldLabel(openReleasePr.labels, DEFAULT_RELEASE_HOLD_LABELS) !== null) {
    return "human-hold-label";
  }
  const thresholdHours = ctx.policy.watchdog.releasePrMaxAgeHours;
  const ageHours = staleAgeHours(openReleasePr.createdAt, thresholdHours, ctx);
  if (typeof ageHours === "string") {
    return ageHours;
  }
  const ejectionNote =
    openReleasePr.ejectionCountOnHead && openReleasePr.ejectionCountOnHead > 0
      ? ` (${openReleasePr.ejectionCountOnHead} merge-queue ejection(s), last reason: ${openReleasePr.lastRemovalReason ?? "unknown"})`
      : "";
  return Object.freeze({
    kind: "FileBlockerIssue",
    cause: "stale-release-pr",
    dedupeKey: `stale-release-pr:${openReleasePr.headRefName}`,
    title: `Release PR #${openReleasePr.number} (${openReleasePr.headRefName}) stuck open for ${ageHours}h`,
    summary: `Release PR #${openReleasePr.number} on \`${openReleasePr.headRefName}\` at \`${openReleasePr.headSha.slice(0, 12)}\` has remained unqueued for ${ageHours}h (threshold ${thresholdHours}h)${ejectionNote}.`,
    prNumber: openReleasePr.number,
    ageHours,
    thresholdHours,
  });
}

function evaluateOldestFragment(
  fragment: UnconsumedFragmentHealth,
  ctx: EvaluationContext,
): WatchdogIntent | string {
  const thresholdHours = ctx.policy.watchdog.unconsumedFragmentMaxAgeHours;
  const ageHours = staleAgeHours(fragment.createdAt, thresholdHours, ctx);
  if (typeof ageHours === "string") {
    return ageHours;
  }
  return Object.freeze({
    kind: "FileBlockerIssue",
    cause: "stale-unconsumed-fragment",
    dedupeKey: "stale-unconsumed-fragment",
    title: `Unconsumed release fragment ${fragment.path} waiting ${ageHours}h`,
    summary: `Changelog fragment \`${fragment.path}\` has waited ${ageHours}h on main without releasing (threshold ${thresholdHours}h).`,
    fragmentPath: fragment.path,
    ageHours,
    thresholdHours,
  });
}

function evaluateStrandedPr(
  candidate: StrandedPrCandidate,
  ctx: EvaluationContext,
): WatchdogIntent | string {
  if (candidate.isInMergeQueue) {
    return "still-in-merge-queue";
  }
  if (candidate.isDraft) {
    return "pr-is-draft";
  }
  if (candidate.isCrossRepository) {
    return "pr-is-fork";
  }
  if (!candidate.isTrustedAuthor) {
    return "untrusted-author";
  }
  if (matchesOwnedBranchPrefix(candidate.headRefName, ctx.policy.ownedBranchPrefixes)) {
    return "owned-branch";
  }
  if (candidate.labelsTruncated) {
    return "labels-truncated";
  }
  if (findMatchingHoldLabel(candidate.labels, ctx.holdLabels) !== null) {
    return "already-held-or-escalated";
  }
  const removalReason = candidate.lastRemovalReason.trim().toLowerCase();
  if (!ctx.actionableReasons.has(removalReason)) {
    return "non-actionable-removal-reason";
  }
  if (candidate.hasRecentUnblockAttempt) {
    return "unblock-in-flight";
  }
  const strandedMs = elapsedMs(candidate.lastRemovedAt, ctx.now);
  if (strandedMs === null) {
    return "invalid-timestamp";
  }
  const graceMinutes = ctx.policy.watchdog.strandedPrGraceMinutes;
  if (strandedMs < graceMinutes * MS_PER_MINUTE) {
    return "within-grace-window";
  }
  const strandedMinutes = Math.floor(strandedMs / MS_PER_MINUTE);
  return Object.freeze({
    kind: "EscalateStrandedPr",
    prNumber: candidate.number,
    headRefName: candidate.headRefName,
    headSha: candidate.headSha,
    removalReason,
    strandedMinutes,
    graceMinutes,
    detail: `PR #${candidate.number} has been stranded outside the merge queue for ${strandedMinutes}m after "${removalReason}" (grace window ${graceMinutes}m).`,
  });
}

export function evaluateWatchdogFindings(
  input: WatchdogHealthInput,
  policy: MergeQueuePolicy,
  now: Date,
): WatchdogEvaluation {
  if (!(now instanceof Date) || Number.isNaN(now.getTime())) {
    throw new RangeError("evaluateWatchdogFindings requires a valid Date for now");
  }
  const evaluatedAt = now.toISOString();
  if (!policy.watchdog.enabled) {
    return Object.freeze({
      enabled: false,
      evaluatedAt,
      intents: Object.freeze([]),
      skipped: Object.freeze([]),
    });
  }

  const intents: WatchdogIntent[] = [];
  const skipped: WatchdogSkipRecord[] = [];
  const ctx: EvaluationContext = {
    policy,
    now,
    holdLabels: resolveDefaultHoldLabels(policy),
    actionableReasons: actionableReasonSet(policy),
  };
  const record = (subject: string, outcome: WatchdogIntent | string): void => {
    if (typeof outcome === "string") {
      skipped.push(Object.freeze({ subject, reason: outcome }));
    } else {
      intents.push(outcome);
    }
  };

  if (input.openReleasePr) {
    record(`release-pr:#${input.openReleasePr.number}`, evaluateReleasePr(input.openReleasePr, ctx));
  }
  if (input.oldestUnconsumedFragment) {
    record(
      `fragment:${input.oldestUnconsumedFragment.path}`,
      evaluateOldestFragment(input.oldestUnconsumedFragment, ctx),
    );
  }
  const seenPrNumbers = new Set<number>();
  for (const candidate of input.ejectedRegularPrs) {
    const subject = `pr:#${candidate.number}`;
    if (seenPrNumbers.has(candidate.number)) {
      record(subject, "duplicate-pr");
      continue;
    }
    seenPrNumbers.add(candidate.number);
    record(subject, evaluateStrandedPr(candidate, ctx));
  }

  return Object.freeze({
    enabled: true,
    evaluatedAt,
    intents: Object.freeze(intents),
    skipped: Object.freeze(skipped),
  });
}
