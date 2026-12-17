import { DEFAULT_HOLD_LABELS } from "./classify-ejection.ts";
import type { MergeQueuePolicy } from "./config.ts";
import { matchesOwnedBranchPrefix } from "./config.ts";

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

export interface WatchdogEvaluateOptions {
  readonly holdLabels?: readonly string[] | undefined;
  readonly releaseHoldLabels?: readonly string[] | undefined;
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

export type WatchdogIntent = FileBlockerIssueIntent | EscalateStrandedPrIntent;

export interface WatchdogSkipRecord {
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

function hasAnyLabel(labels: readonly string[], targets: readonly string[]): boolean {
  const targetSet = new Set(targets.map((label) => label.trim().toLowerCase()));
  return labels.some((label) => targetSet.has(label.trim().toLowerCase()));
}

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
  readonly releaseHoldLabels: readonly string[];
  readonly actionableReasons: ReadonlySet<string>;
  readonly intents: WatchdogIntent[];
  readonly skipped: WatchdogSkipRecord[];
}

function evaluateReleasePr(
  openReleasePr: OpenReleasePrHealth | null,
  ctx: EvaluationContext,
): void {
  if (!openReleasePr) {
    return;
  }
  const subject = `release-pr:#${openReleasePr.number}`;
  if (openReleasePr.isInMergeQueue) {
    ctx.skipped.push(Object.freeze({ subject, reason: "still-in-merge-queue" }));
    return;
  }
  if (openReleasePr.labelsTruncated === true) {
    ctx.skipped.push(Object.freeze({ subject, reason: "labels-truncated" }));
    return;
  }
  if (hasAnyLabel(openReleasePr.labels, ctx.releaseHoldLabels)) {
    ctx.skipped.push(Object.freeze({ subject, reason: "human-hold-label" }));
    return;
  }
  const ageMs = elapsedMs(openReleasePr.createdAt, ctx.now);
  if (ageMs === null) {
    ctx.skipped.push(Object.freeze({ subject, reason: "invalid-timestamp" }));
    return;
  }
  const ageHours = roundOneDecimal(ageMs / MS_PER_HOUR);
  const thresholdHours = ctx.policy.watchdog.releasePrMaxAgeHours;
  if (ageMs < thresholdHours * MS_PER_HOUR) {
    ctx.skipped.push(Object.freeze({ subject, reason: "within-age-threshold" }));
    return;
  }
  if (!ctx.policy.releaseCircuitBreaker.blockerIssue.enabled) {
    ctx.skipped.push(Object.freeze({ subject, reason: "blocker-issue-disabled" }));
    return;
  }
  const ejectionNote =
    openReleasePr.ejectionCountOnHead && openReleasePr.ejectionCountOnHead > 0
      ? ` (${openReleasePr.ejectionCountOnHead} merge-queue ejection(s), last reason: ${openReleasePr.lastRemovalReason ?? "unknown"})`
      : "";
  ctx.intents.push(
    Object.freeze({
      kind: "FileBlockerIssue",
      cause: "stale-release-pr",
      dedupeKey: `stale-release-pr:${openReleasePr.headRefName}`,
      title: `Release PR #${openReleasePr.number} (${openReleasePr.headRefName}) stuck open for ${ageHours}h`,
      summary: `Release PR #${openReleasePr.number} on \`${openReleasePr.headRefName}\` at \`${openReleasePr.headSha.slice(0, 12)}\` has remained unqueued for ${ageHours}h (threshold ${thresholdHours}h)${ejectionNote}.`,
      prNumber: openReleasePr.number,
      ageHours,
      thresholdHours,
    }),
  );
}

function evaluateOldestFragment(
  fragment: UnconsumedFragmentHealth | null,
  ctx: EvaluationContext,
): void {
  if (!fragment) {
    return;
  }
  const subject = `fragment:${fragment.path}`;
  const ageMs = elapsedMs(fragment.createdAt, ctx.now);
  if (ageMs === null) {
    ctx.skipped.push(Object.freeze({ subject, reason: "invalid-timestamp" }));
    return;
  }
  const ageHours = roundOneDecimal(ageMs / MS_PER_HOUR);
  const thresholdHours = ctx.policy.watchdog.unconsumedFragmentMaxAgeHours;
  if (ageMs < thresholdHours * MS_PER_HOUR) {
    ctx.skipped.push(Object.freeze({ subject, reason: "within-age-threshold" }));
    return;
  }
  if (!ctx.policy.releaseCircuitBreaker.blockerIssue.enabled) {
    ctx.skipped.push(Object.freeze({ subject, reason: "blocker-issue-disabled" }));
    return;
  }
  ctx.intents.push(
    Object.freeze({
      kind: "FileBlockerIssue",
      cause: "stale-unconsumed-fragment",
      dedupeKey: "stale-unconsumed-fragment",
      title: `Unconsumed release fragment ${fragment.path} waiting ${ageHours}h`,
      summary: `Changelog fragment \`${fragment.path}\` has waited ${ageHours}h on main without releasing (threshold ${thresholdHours}h).`,
      fragmentPath: fragment.path,
      ageHours,
      thresholdHours,
    }),
  );
}

function evaluateStrandedPr(
  candidate: StrandedPrCandidate,
  ctx: EvaluationContext,
): void {
  const subject = `pr:#${candidate.number}`;
  if (candidate.isInMergeQueue) {
    ctx.skipped.push(Object.freeze({ subject, reason: "still-in-merge-queue" }));
    return;
  }
  if (candidate.isDraft) {
    ctx.skipped.push(Object.freeze({ subject, reason: "pr-is-draft" }));
    return;
  }
  if (candidate.isCrossRepository === true) {
    ctx.skipped.push(Object.freeze({ subject, reason: "pr-is-fork" }));
    return;
  }
  if (!candidate.isTrustedAuthor) {
    ctx.skipped.push(Object.freeze({ subject, reason: "untrusted-author" }));
    return;
  }
  if (matchesOwnedBranchPrefix(candidate.headRefName, ctx.policy.ownedBranchPrefixes)) {
    ctx.skipped.push(Object.freeze({ subject, reason: "owned-branch" }));
    return;
  }
  if (candidate.labelsTruncated === true) {
    ctx.skipped.push(Object.freeze({ subject, reason: "labels-truncated" }));
    return;
  }
  if (hasAnyLabel(candidate.labels, ctx.holdLabels)) {
    ctx.skipped.push(Object.freeze({ subject, reason: "already-held-or-escalated" }));
    return;
  }
  const removalReason = candidate.lastRemovalReason.trim().toLowerCase();
  if (!ctx.actionableReasons.has(removalReason)) {
    ctx.skipped.push(Object.freeze({ subject, reason: "non-actionable-removal-reason" }));
    return;
  }
  if (candidate.hasRecentUnblockAttempt === true) {
    ctx.skipped.push(Object.freeze({ subject, reason: "unblock-in-flight" }));
    return;
  }
  const strandedMs = elapsedMs(candidate.lastRemovedAt, ctx.now);
  if (strandedMs === null) {
    ctx.skipped.push(Object.freeze({ subject, reason: "invalid-timestamp" }));
    return;
  }
  const graceMinutes = ctx.policy.watchdog.strandedPrGraceMinutes;
  if (strandedMs < graceMinutes * MS_PER_MINUTE) {
    ctx.skipped.push(Object.freeze({ subject, reason: "within-grace-window" }));
    return;
  }
  const strandedMinutes = Math.floor(strandedMs / MS_PER_MINUTE);
  ctx.intents.push(
    Object.freeze({
      kind: "EscalateStrandedPr",
      prNumber: candidate.number,
      headRefName: candidate.headRefName,
      headSha: candidate.headSha,
      removalReason,
      strandedMinutes,
      graceMinutes,
      detail: `PR #${candidate.number} has been stranded outside the merge queue for ${strandedMinutes}m after "${removalReason}" (grace window ${graceMinutes}m).`,
    }),
  );
}

export function evaluateWatchdogFindings(
  input: WatchdogHealthInput,
  policy: MergeQueuePolicy,
  now: Date,
  options: WatchdogEvaluateOptions = {},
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
    holdLabels: options.holdLabels ?? DEFAULT_HOLD_LABELS,
    releaseHoldLabels: options.releaseHoldLabels ?? DEFAULT_RELEASE_HOLD_LABELS,
    actionableReasons: new Set(
      policy.actionableRemovalReasons.map((reason) => reason.trim().toLowerCase()),
    ),
    intents,
    skipped,
  };

  evaluateReleasePr(input.openReleasePr, ctx);
  evaluateOldestFragment(input.oldestUnconsumedFragment, ctx);
  const seenPrNumbers = new Set<number>();
  for (const candidate of input.ejectedRegularPrs) {
    if (seenPrNumbers.has(candidate.number)) {
      skipped.push(Object.freeze({ subject: `pr:#${candidate.number}`, reason: "duplicate-pr" }));
      continue;
    }
    seenPrNumbers.add(candidate.number);
    evaluateStrandedPr(candidate, ctx);
  }

  return Object.freeze({
    enabled: true,
    evaluatedAt,
    intents: Object.freeze(intents),
    skipped: Object.freeze(skipped),
  });
}
