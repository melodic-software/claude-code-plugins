import { readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { paginate } from "../../scripts/lib/github-client.mjs";
import { blockerDedupeMarker } from "../merge-queue/blocker-issue-publisher.ts";
import type { MergeQueuePolicy } from "../merge-queue/config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY, loadPipelineMergeQueueConfig } from "../merge-queue/config.ts";
import type { GitHubClient, MergeQueueSnapshotReader } from "../merge-queue/github-queue-reader.ts";
import {
  createGitHubQueueReader,
  resolveGitHubClient,
  splitRepository,
} from "../merge-queue/github-queue-reader.ts";
import type {
  ActiveReleaseBlocker,
  ReleaseCircuitBreakerDecision,
  ReleaseEjectionRecord,
  ReleasePrCircuitSnapshot,
} from "./circuit-breaker.ts";
import { evaluateReleaseCircuitBreaker } from "./circuit-breaker.ts";

export const RELEASE_BLOCKER_DEDUPE_KEY = "release-circuit-breaker:release/plugins";
export const STALE_RELEASE_PR_DEDUPE_KEY = "stale-release-pr:release/plugins";

const DEFAULT_CREATOR_LOGIN = "github-actions[bot]";
const STATE_MARKER_RE =
  /<!--\s*release-circuit-breaker-state\s+trippedBaseSha=([0-9a-f]{40})\s+trippedHeadSha=([0-9a-f]{40})\s*-->/iu;
const FAILURE_CHECK_CONCLUSIONS = new Set([
  "failure",
  "timed_out",
  "action_required",
  "startup_failure",
]);
const ROLLUP_CHECK_NAMES = new Set(["ci status", "ci-status"]);
const DEFAULT_MAX_CHECK_RUN_LOOKUPS = 6;
const MAX_CHECK_RUN_LOOKUPS_CEILING = 20;

interface CircuitBreakerCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly BLOCKER_READ_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly ACTIVE_BLOCKER_JSON?: string | undefined;
}

interface CircuitBreakerCliDeps {
  readonly policy?: MergeQueuePolicy | undefined;
  readonly github?: GitHubClient | undefined;
  readonly reader?: MergeQueueSnapshotReader | undefined;
  readonly activeBlocker?: ActiveReleaseBlocker | null | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

interface QueueHeadGuardInput {
  readonly headSha: string;
  readonly ejectionsOnHead: readonly ReleaseEjectionRecord[];
}

interface QueueHeadGuardResult {
  readonly allow: boolean;
  readonly reason: string;
  readonly actionableEjectionCount: number;
  readonly threshold: number;
}

interface RawIssue {
  readonly number?: number;
  readonly body?: string | null;
  readonly pull_request?: unknown;
  readonly user?: { readonly login?: string } | null;
}

export function renderCircuitBreakerStateMarker(
  trippedBaseSha: string,
  trippedHeadSha: string,
): string {
  return `<!-- release-circuit-breaker-state trippedBaseSha=${trippedBaseSha.trim().toLowerCase()} trippedHeadSha=${trippedHeadSha.trim().toLowerCase()} -->`;
}

function parseCircuitBreakerStateMarker(
  body: string | null | undefined,
): { readonly trippedBaseSha: string; readonly trippedHeadSha: string } | null {
  const match = STATE_MARKER_RE.exec(String(body ?? ""));
  if (!match?.[1] || !match[2]) {
    return null;
  }
  return Object.freeze({
    trippedBaseSha: match[1].toLowerCase(),
    trippedHeadSha: match[2].toLowerCase(),
  });
}

function firstTrimmedLine(text: string | null | undefined): string {
  return String(text ?? "").trimStart().split(/\r?\n/u)[0]?.trim() ?? "";
}

async function findOpenReleaseBlocker(
  github: GitHubClient,
  repository: string,
  creatorLogin: string = DEFAULT_CREATOR_LOGIN,
): Promise<ActiveReleaseBlocker | null> {
  const [owner, repo] = splitRepository(repository);
  const marker = blockerDedupeMarker(RELEASE_BLOCKER_DEDUPE_KEY);
  const issues = (await paginate(
    github,
    `/repos/${owner}/${repo}/issues?state=open&creator=${encodeURIComponent(creatorLogin)}`,
    10,
  )) as readonly RawIssue[];
  const expectedCreator = creatorLogin.toLowerCase();
  const matched = issues
    .filter(
      (issue) =>
        issue.pull_request == null &&
        typeof issue.number === "number" &&
        Number.isSafeInteger(issue.number) &&
        issue.number >= 1 &&
        String(issue.user?.login ?? "").toLowerCase() === expectedCreator &&
        firstTrimmedLine(issue.body) === marker,
    )
    .sort((left, right) => Number(right.number ?? 0) - Number(left.number ?? 0))[0];

  if (!matched || typeof matched.number !== "number") {
    return null;
  }
  const state = parseCircuitBreakerStateMarker(matched.body);
  if (!state) {
    return null;
  }
  return Object.freeze({
    issueNumber: matched.number,
    trippedBaseSha: state.trippedBaseSha,
    trippedHeadSha: state.trippedHeadSha,
  });
}

function resolvePolicy(env: CircuitBreakerCliEnv, override?: MergeQueuePolicy): MergeQueuePolicy {
  if (override) {
    return override;
  }
  const configFile = env.PIPELINE_CONFIG_FILE?.trim();
  return configFile ? loadPipelineMergeQueueConfig(configFile).policy : DEFAULT_MERGE_QUEUE_POLICY;
}

function resolveOptionalGitHubClient(
  env: CircuitBreakerCliEnv,
  deps: CircuitBreakerCliDeps,
): GitHubClient | null {
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  if (!repository) {
    return null;
  }
  if (!deps.github && !env.BLOCKER_READ_TOKEN?.trim()) {
    return null;
  }
  return resolveGitHubClient({
    repository,
    github: deps.github,
    token: env.BLOCKER_READ_TOKEN?.trim(),
    apiUrl: env.GITHUB_API_URL || undefined,
  });
}

async function resolveActiveBlocker(
  snapshotInput: ReleasePrCircuitSnapshot,
  env: CircuitBreakerCliEnv,
  deps: CircuitBreakerCliDeps,
  github: GitHubClient | null,
): Promise<ActiveReleaseBlocker | null> {
  if (deps.activeBlocker !== undefined) {
    return deps.activeBlocker;
  }
  if (snapshotInput.activeBlocker !== undefined) {
    return snapshotInput.activeBlocker;
  }
  const envBlocker = env.ACTIVE_BLOCKER_JSON?.trim();
  if (envBlocker) {
    const parsed = JSON.parse(envBlocker) as ActiveReleaseBlocker | null;
    return parsed && typeof parsed.issueNumber === "number" ? parsed : null;
  }
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  if (!repository || !github) {
    return null;
  }
  return findOpenReleaseBlocker(github, repository);
}

function extractFailingCheckNames(
  checkRuns: readonly { readonly name: string; readonly conclusion: string | null }[],
): readonly string[] {
  const seen = new Set<string>();
  const concrete: string[] = [];
  const rollups: string[] = [];
  for (const run of checkRuns) {
    const conclusion = String(run.conclusion ?? "").trim().toLowerCase();
    if (!FAILURE_CHECK_CONCLUSIONS.has(conclusion)) {
      continue;
    }
    const name = run.name.trim();
    const key = name.toLowerCase();
    if (!name || seen.has(key)) {
      continue;
    }
    seen.add(key);
    if (ROLLUP_CHECK_NAMES.has(key)) {
      rollups.push(name);
    } else {
      concrete.push(name);
    }
  }
  return Object.freeze(concrete.length > 0 ? concrete : rollups);
}

function isEligibleForCheckEnrichment(
  record: ReleaseEjectionRecord,
  normalizedHead: string,
  actionableReasons: ReadonlySet<string>,
): boolean {
  if (record.failingChecks && record.failingChecks.length > 0) {
    return false;
  }
  if (!record.beforeCommitOid || record.beforeCommitOid.trim().length === 0) {
    return false;
  }
  const matchesHead =
    Boolean(record.onCurrentHead) ||
    record.beforeCommitOid.trim().toLowerCase() === normalizedHead;
  return matchesHead && actionableReasons.has(record.reason.trim().toLowerCase());
}

function activeBlockerShortCircuits(
  snapshot: ReleasePrCircuitSnapshot,
  activeBlocker: ActiveReleaseBlocker | null,
  policy: MergeQueuePolicy,
): boolean {
  if (!policy.releaseCircuitBreaker.enabled || !activeBlocker) {
    return false;
  }
  const normalizedMain = snapshot.currentMainSha.trim().toLowerCase();
  const normalizedTrippedBase = activeBlocker.trippedBaseSha.trim().toLowerCase();
  const mainAdvanced = normalizedMain !== normalizedTrippedBase;
  if (!mainAdvanced || !policy.releaseCircuitBreaker.autoResumeOnMainAdvance) {
    return true;
  }
  const normalizedBase = snapshot.baseSha.trim().toLowerCase();
  return normalizedBase.length > 0 && normalizedMain.length > 0 && normalizedBase !== normalizedMain;
}

function collectCheckLookupOids(
  ejections: readonly ReleaseEjectionRecord[],
  normalizedHead: string,
  actionableReasons: ReadonlySet<string>,
  maxLookups: number,
): readonly string[] {
  const lookupOids: string[] = [];
  const seenOids = new Set<string>();
  for (let index = ejections.length - 1; index >= 0; index -= 1) {
    const record = ejections[index];
    if (!record || !isEligibleForCheckEnrichment(record, normalizedHead, actionableReasons)) {
      continue;
    }
    const oid = (record.beforeCommitOid ?? "").trim();
    const key = oid.toLowerCase();
    if (!oid || seenOids.has(key)) {
      continue;
    }
    seenOids.add(key);
    lookupOids.push(oid);
    if (lookupOids.length >= maxLookups) {
      break;
    }
  }
  return lookupOids;
}

async function fetchFailingChecksByOid(
  reader: MergeQueueSnapshotReader,
  lookupOids: readonly string[],
): Promise<ReadonlyMap<string, readonly string[]>> {
  const failingByOid = new Map<string, readonly string[]>();
  for (const oid of lookupOids) {
    try {
      const checkRuns = await reader.readCommitCheckRuns(oid);
      const names = extractFailingCheckNames(checkRuns);
      if (names.length > 0) {
        failingByOid.set(oid.toLowerCase(), names);
      }
    } catch (error: unknown) {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(
        `run-circuit-breaker: check-run lookup failed for ${oid.slice(0, 12)}: ${message}\n`,
      );
    }
  }
  return failingByOid;
}

function applyFailingChecksToEjections(
  ejections: readonly ReleaseEjectionRecord[],
  context: {
    readonly normalizedHead: string;
    readonly actionableReasons: ReadonlySet<string>;
    readonly failingByOid: ReadonlyMap<string, readonly string[]>;
  },
): readonly ReleaseEjectionRecord[] {
  return Object.freeze(
    ejections.map((record) => {
      if (
        !isEligibleForCheckEnrichment(record, context.normalizedHead, context.actionableReasons)
      ) {
        return record;
      }
      const oidKey = (record.beforeCommitOid ?? "").trim().toLowerCase();
      const names = context.failingByOid.get(oidKey);
      if (!names || names.length === 0) {
        return record;
      }
      return Object.freeze({
        ...record,
        failingChecks: names,
      });
    }),
  );
}

async function enrichEjectionsWithFailingChecks(
  snapshot: ReleasePrCircuitSnapshot,
  policy: MergeQueuePolicy,
  reader: MergeQueueSnapshotReader | null,
): Promise<readonly ReleaseEjectionRecord[]> {
  if (
    !reader ||
    !policy.releaseCircuitBreaker.enabled ||
    snapshot.isInMergeQueue ||
    snapshot.hasHoldLabel ||
    snapshot.ejectionsOnHead.length === 0
  ) {
    return snapshot.ejectionsOnHead;
  }

  const actionableReasons = new Set(
    policy.actionableRemovalReasons.map((reason) => reason.trim().toLowerCase()),
  );
  const normalizedHead = snapshot.headSha.trim().toLowerCase();
  const maxLookups = Math.min(
    MAX_CHECK_RUN_LOOKUPS_CEILING,
    Math.max(DEFAULT_MAX_CHECK_RUN_LOOKUPS, policy.releaseCircuitBreaker.tripAfterSameCheckFailures),
  );
  const lookupOids = collectCheckLookupOids(
    snapshot.ejectionsOnHead,
    normalizedHead,
    actionableReasons,
    maxLookups,
  );
  if (lookupOids.length === 0) {
    return snapshot.ejectionsOnHead;
  }

  const failingByOid = await fetchFailingChecksByOid(reader, lookupOids);
  if (failingByOid.size === 0) {
    return snapshot.ejectionsOnHead;
  }
  return applyFailingChecksToEjections(snapshot.ejectionsOnHead, {
    normalizedHead,
    actionableReasons,
    failingByOid,
  });
}

async function evaluateCircuitBreakerCli(
  snapshotInput: ReleasePrCircuitSnapshot,
  env: CircuitBreakerCliEnv = process.env,
  deps: CircuitBreakerCliDeps = {},
): Promise<ReleaseCircuitBreakerDecision> {
  const policy = resolvePolicy(env, deps.policy);
  const github = resolveOptionalGitHubClient(env, deps);
  const activeBlocker = await resolveActiveBlocker(snapshotInput, env, deps, github);
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  const reader =
    deps.reader ??
    (github && repository ? createGitHubQueueReader({ repository, github }) : null);
  const ejectionsOnHead = activeBlockerShortCircuits(snapshotInput, activeBlocker, policy)
    ? snapshotInput.ejectionsOnHead
    : await enrichEjectionsWithFailingChecks(snapshotInput, policy, reader);
  const snapshot: ReleasePrCircuitSnapshot = Object.freeze({
    ...snapshotInput,
    ejectionsOnHead,
    activeBlocker,
  });
  return evaluateReleaseCircuitBreaker(snapshot, policy);
}

function evaluateQueueHeadGuard(
  input: QueueHeadGuardInput,
  env: CircuitBreakerCliEnv = process.env,
  deps: { readonly policy?: MergeQueuePolicy | undefined } = {},
): QueueHeadGuardResult {
  const policy = resolvePolicy(env, deps.policy);
  const threshold = policy.releaseCircuitBreaker.tripAfterEjections;
  if (!policy.releaseCircuitBreaker.enabled) {
    return Object.freeze({
      allow: true,
      reason: "circuit-breaker-disabled",
      actionableEjectionCount: 0,
      threshold,
    });
  }
  const actionableReasons = new Set(
    policy.actionableRemovalReasons.map((reason) => reason.trim().toLowerCase()),
  );
  const normalizedHead = input.headSha.trim().toLowerCase();
  const actionableCount = input.ejectionsOnHead.filter((record) => {
    const matchesHead =
      record.beforeCommitOid === null ||
      Boolean(record.onCurrentHead) ||
      record.beforeCommitOid.trim().toLowerCase() === normalizedHead;
    return matchesHead && actionableReasons.has(record.reason.trim().toLowerCase());
  }).length;
  if (actionableCount >= threshold) {
    return Object.freeze({
      allow: false,
      reason: "ejection-threshold-reached",
      actionableEjectionCount: actionableCount,
      threshold,
    });
  }
  return Object.freeze({
    allow: true,
    reason: "below-ejection-threshold",
    actionableEjectionCount: actionableCount,
    threshold,
  });
}

async function runCircuitBreakerCommand(
  mode: string,
  stdinText: string,
  env: CircuitBreakerCliEnv = process.env,
  deps: CircuitBreakerCliDeps = {},
): Promise<number> {
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));
  if (mode === "evaluate") {
    const input = JSON.parse(stdinText) as ReleasePrCircuitSnapshot;
    const decision = await evaluateCircuitBreakerCli(input, env, deps);
    writeStdout(`${JSON.stringify(decision)}\n`);
    return 0;
  }
  if (mode === "check-queue-head") {
    const input = JSON.parse(stdinText) as QueueHeadGuardInput;
    const result = evaluateQueueHeadGuard(input, env, deps);
    writeStdout(`${JSON.stringify(result)}\n`);
    return 0;
  }
  throw new Error(`Unknown run-circuit-breaker mode "${mode}": expected evaluate or check-queue-head`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const mode = process.argv[2] ?? "evaluate";
  const stdinText = readFileSync(0, "utf8");
  runCircuitBreakerCommand(mode, stdinText)
    .then((code) => {
      process.exitCode = code;
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`run-circuit-breaker: ${message}\n`);
      process.exitCode = 1;
    });
}
