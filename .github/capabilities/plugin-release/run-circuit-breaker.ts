import { readFileSync } from "node:fs";
import process from "node:process";

import { paginate } from "../../scripts/lib/github-client.mjs";
import { blockerDedupeMarker } from "../merge-queue/blocker-issue-publisher.ts";
import type { MergeQueuePolicy } from "../merge-queue/config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY, loadPipelineMergeQueueConfig } from "../merge-queue/config.ts";
import type { GitHubClient } from "../merge-queue/github-queue-reader.ts";
import { resolveGitHubClient, splitRepository } from "../merge-queue/github-queue-reader.ts";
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

export interface CircuitBreakerCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly BLOCKER_READ_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly ACTIVE_BLOCKER_JSON?: string | undefined;
}

export interface CircuitBreakerCliDeps {
  readonly policy?: MergeQueuePolicy | undefined;
  readonly github?: GitHubClient | undefined;
  readonly activeBlocker?: ActiveReleaseBlocker | null | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

export interface QueueHeadGuardInput {
  readonly headSha: string;
  readonly ejectionsOnHead: readonly ReleaseEjectionRecord[];
}

export interface QueueHeadGuardResult {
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

export function parseCircuitBreakerStateMarker(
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

export async function findOpenReleaseBlocker(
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

async function resolveActiveBlocker(
  snapshotInput: ReleasePrCircuitSnapshot,
  env: CircuitBreakerCliEnv,
  deps: CircuitBreakerCliDeps,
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
  if (!repository) {
    return null;
  }
  if (!deps.github && !env.BLOCKER_READ_TOKEN?.trim()) {
    return null;
  }
  const github = resolveGitHubClient({
    repository,
    github: deps.github,
    token: env.BLOCKER_READ_TOKEN?.trim(),
    apiUrl: env.GITHUB_API_URL || undefined,
  });
  return findOpenReleaseBlocker(github, repository);
}

export async function evaluateCircuitBreakerCli(
  snapshotInput: ReleasePrCircuitSnapshot,
  env: CircuitBreakerCliEnv = process.env,
  deps: CircuitBreakerCliDeps = {},
): Promise<ReleaseCircuitBreakerDecision> {
  const policy = resolvePolicy(env, deps.policy);
  const activeBlocker = await resolveActiveBlocker(snapshotInput, env, deps);
  const snapshot: ReleasePrCircuitSnapshot = Object.freeze({
    ...snapshotInput,
    activeBlocker,
  });
  return evaluateReleaseCircuitBreaker(snapshot, policy);
}

export function evaluateQueueHeadGuard(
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

export async function runCircuitBreakerCommand(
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

if (process.argv[1]?.endsWith("run-circuit-breaker.ts")) {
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
