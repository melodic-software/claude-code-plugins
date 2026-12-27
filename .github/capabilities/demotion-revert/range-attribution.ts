import { IDENTITY_LOGIN_PATTERN, SHA40_PATTERN } from "./run-gate.ts";

export const MAX_RANGE_COMMITS = 300;
const MAX_MERGE_QUEUE_RANGE_PRS = 100;

const UNKNOWN_RANGE_SUFFIX =
  "so the merges this failure covers are unknown; only the head commit is listed.";
const SUBJECT_PR_PATTERN = /\(#([0-9]+)\)$/u;

export type NoRangeReason =
  | "base-read-failed"
  | "no-green-base"
  | "same-commit"
  | "compare-read-failed"
  | "too-many-commits"
  | "chain-misses-base";

export interface GreenRunCandidate {
  readonly head_branch?: string | null;
  readonly event?: string | null;
  readonly created_at?: string | null;
  readonly head_sha?: string | null;
}

export interface CompareCommit {
  readonly sha: string;
  readonly parentSha: string;
  readonly author: string;
  readonly subject: string;
}

export interface RangeCommitEntry {
  readonly sha: string;
  readonly author: string;
  readonly subject: string;
}

export type RangeAttributionResult =
  | {
      readonly ok: true;
      readonly base: string;
      readonly range: readonly RangeCommitEntry[];
    }
  | {
      readonly ok: false;
      readonly reason: NoRangeReason;
      readonly message: string;
      readonly base?: string | undefined;
    };

interface MergeQueueActor {
  readonly __typename?: string | null;
  readonly login?: string | null;
}

export interface MergeQueueEventNode {
  readonly actor?: MergeQueueActor | null;
  readonly enqueuer?: MergeQueueActor | null;
}

export interface MergeQueueRateLimit {
  readonly cost?: number | null;
  readonly remaining?: number | null;
}

export interface MergeQueueClassification {
  readonly lane: boolean;
  readonly logLine?: string | undefined;
}

export function noRangeMessage(
  reason: NoRangeReason,
  options: { readonly base?: string | undefined; readonly totalCommits?: number | undefined } = {},
): string {
  const base = options.base ?? "";
  switch (reason) {
    case "base-read-failed":
      return `Main's earlier full runs could not be read, ${UNKNOWN_RANGE_SUFFIX}`;
    case "no-green-base":
      return `No green full run on main came before this one, ${UNKNOWN_RANGE_SUFFIX}`;
    case "same-commit":
      return "Main's last green full run is at this same commit, so no merge is implicated; only the head commit is listed.";
    case "compare-read-failed":
      return `The commits since main's last green full run at \`${base}\` could not be listed, ${UNKNOWN_RANGE_SUFFIX}`;
    case "too-many-commits":
      return `The ${options.totalCommits ?? 0} commits since main's last green full run at \`${base}\` are more than the ${MAX_RANGE_COMMITS} this check lists, ${UNKNOWN_RANGE_SUFFIX}`;
    case "chain-misses-base":
      return `Main's first-parent history from this commit does not reach its last green full run at \`${base}\`, ${UNKNOWN_RANGE_SUFFIX}`;
  }
}

export function selectGreenBaseRun(
  runs: readonly GreenRunCandidate[],
  runCreated: string,
): string | null {
  let bestCreated = "";
  let bestSha: string | null = null;
  for (const run of runs) {
    if (run.head_branch !== "main") continue;
    if (run.event !== "schedule" && run.event !== "workflow_dispatch") continue;
    const createdAt = run.created_at ?? "";
    if (!createdAt || createdAt >= runCreated) continue;
    if (!bestCreated || createdAt > bestCreated) {
      bestCreated = createdAt;
      bestSha = run.head_sha ?? null;
    }
  }
  return bestSha;
}

export type RangeAttributionFailure = Extract<RangeAttributionResult, { readonly ok: false }>;

export function evaluateBaseSha(
  base: string | null,
  headSha: string,
): RangeAttributionFailure | null {
  if (!base || !SHA40_PATTERN.test(base)) {
    return {
      ok: false,
      reason: "no-green-base",
      message: noRangeMessage("no-green-base"),
    };
  }
  if (base === headSha) {
    return {
      ok: false,
      reason: "same-commit",
      base,
      message: noRangeMessage("same-commit", { base }),
    };
  }
  return null;
}

export function attributeCommitRange(options: {
  readonly base: string;
  readonly headSha: string;
  readonly totalCommits: number;
  readonly commits: readonly CompareCommit[];
  readonly maxCommits?: number | undefined;
}): RangeAttributionResult {
  const maxCommits = options.maxCommits ?? MAX_RANGE_COMMITS;
  const baseCheck = evaluateBaseSha(options.base, options.headSha);
  if (baseCheck !== null) {
    return baseCheck;
  }
  if (options.totalCommits > maxCommits) {
    return {
      ok: false,
      reason: "too-many-commits",
      base: options.base,
      message: noRangeMessage("too-many-commits", {
        base: options.base,
        totalCommits: options.totalCommits,
      }),
    };
  }

  const bySha = new Map<string, CompareCommit>();
  for (const commit of options.commits) {
    if (commit.sha) {
      bySha.set(commit.sha, commit);
    }
  }

  const reversed: RangeCommitEntry[] = [];
  const visited = new Set<string>();
  let cursor = options.headSha;
  while (cursor && cursor !== options.base && bySha.has(cursor) && !visited.has(cursor)) {
    visited.add(cursor);
    const current = bySha.get(cursor);
    if (!current) break;
    reversed.push({
      sha: current.sha,
      author: current.author,
      subject: current.subject,
    });
    cursor = current.parentSha;
  }

  if (cursor !== options.base) {
    return {
      ok: false,
      reason: "chain-misses-base",
      base: options.base,
      message: noRangeMessage("chain-misses-base", { base: options.base }),
    };
  }

  reversed.reverse();
  return {
    ok: true,
    base: options.base,
    range: reversed,
  };
}

export function extractPrNumberFromSubject(subject: string): number | null {
  const match = SUBJECT_PR_PATTERN.exec(subject);
  if (!match?.[1]) return null;
  const parsed = Number(match[1]);
  return Number.isSafeInteger(parsed) ? parsed : null;
}

export function collectMergeQueuePrNumbers(options: {
  readonly explicitPrNumbers?: readonly number[] | undefined;
  readonly range?: readonly RangeCommitEntry[] | undefined;
  readonly maxRangePrs?: number | undefined;
}): { readonly prNumbers: readonly number[]; readonly missing: boolean } {
  const maxRangePrs = options.maxRangePrs ?? MAX_MERGE_QUEUE_RANGE_PRS;
  const seen = new Set<number>();

  if (options.explicitPrNumbers && options.explicitPrNumbers.length > 0) {
    for (const prNumber of options.explicitPrNumbers) {
      seen.add(prNumber);
    }
    return { prNumbers: [...seen], missing: false };
  }

  const range = options.range ?? [];
  if (range.length === 0 || range.length > maxRangePrs) {
    return { prNumbers: [], missing: true };
  }

  let missing = false;
  for (const commit of range) {
    const prNumber = extractPrNumberFromSubject(commit.subject);
    if (prNumber === null) {
      missing = true;
    } else {
      seen.add(prNumber);
    }
  }
  return { prNumbers: [...seen], missing };
}

function normalizeActorKey(
  login: string | null | undefined,
  typename: string | null | undefined,
): string {
  const lower = (login ?? "").toLowerCase();
  if (typename === "Bot" && !lower.endsWith("[bot]")) {
    return `${lower}[bot]`;
  }
  return lower;
}

export function canLookupMergeQueue(configuredIdentity: string, missing: boolean): boolean {
  return !missing && IDENTITY_LOGIN_PATTERN.test(configuredIdentity);
}

export function classifyMergeQueueResult(options: {
  readonly configuredIdentity: string;
  readonly expectedCount: number;
  readonly rateLimit?: MergeQueueRateLimit | null | undefined;
  readonly nodes: readonly (MergeQueueEventNode | null)[] | null;
}): MergeQueueClassification {
  if (options.nodes === null || options.rateLimit == null) {
    return {
      lane: true,
      logLine: `merge-queue lookup for ${options.expectedCount} pull requests: `,
    };
  }
  const cost = options.rateLimit.cost ?? "";
  const remaining = options.rateLimit.remaining ?? "";
  const summary = `cost ${cost} remaining ${remaining}`;
  const target = options.configuredIdentity.toLowerCase();

  let otherCount = 0;
  for (const node of options.nodes) {
    if (node == null) {
      continue;
    }
    const actorKey = normalizeActorKey(node.actor?.login, node.actor?.__typename);
    const enqueuerKey = normalizeActorKey(node.enqueuer?.login, node.enqueuer?.__typename);
    if (actorKey !== target && enqueuerKey !== target) {
      otherCount += 1;
    }
  }

  const lane = !(otherCount === options.expectedCount && options.expectedCount > 0);
  return {
    lane,
    logLine: `merge-queue lookup for ${options.expectedCount} pull requests: ${summary}`,
  };
}
