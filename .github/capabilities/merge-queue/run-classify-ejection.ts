import { readFileSync } from "node:fs";
import process from "node:process";

import type {
  MergeQueueEjectionDecision,
  MergeQueueEjectionSnapshot,
} from "./classify-ejection.ts";
import { classifyMergeQueueEjection } from "./classify-ejection.ts";
import type { MergeQueuePolicy } from "./config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY, loadMergeQueuePolicyFile } from "./config.ts";
import type { MergeQueueSnapshotReader } from "./github-queue-reader.ts";
import { createGitHubQueueReader } from "./github-queue-reader.ts";
import { parseMergeQueueBranch } from "./queue-ref.ts";

export interface ClassifyEjectionCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly WR_RUN_ID?: string | undefined;
  readonly WR_EVENT?: string | undefined;
  readonly WR_CONCLUSION?: string | undefined;
  readonly WR_HEAD_BRANCH?: string | undefined;
  readonly WR_HEAD_SHA?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly TRUSTED_ACTOR_IDS_JSON?: string | undefined;
  readonly TRUSTED_ACTORS_FILE?: string | undefined;
}

export interface ClassifyEjectionCliDeps {
  readonly reader?: MergeQueueSnapshotReader | undefined;
  readonly policy?: MergeQueuePolicy | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

export interface ClassifyEjectionCliOutput {
  readonly decision: MergeQueueEjectionDecision;
  readonly optionsJson: string;
}

const FAILURE_CONCLUSIONS = new Set([
  "failure",
  "timed_out",
  "action_required",
  "startup_failure",
]);

function parsePositiveInt(raw: string | undefined): number | null {
  const trimmed = String(raw ?? "").trim();
  if (!/^[1-9][0-9]*$/u.test(trimmed)) {
    return null;
  }
  const value = Number(trimmed);
  return Number.isSafeInteger(value) ? value : null;
}

export function loadTrustedActorIdSet(env: ClassifyEjectionCliEnv): ReadonlySet<number> {
  const ids = new Set<number>();
  const rawJson = env.TRUSTED_ACTOR_IDS_JSON?.trim();
  if (rawJson) {
    const parsed = JSON.parse(rawJson) as unknown;
    if (Array.isArray(parsed)) {
      for (const entry of parsed) {
        if (typeof entry === "number" && Number.isSafeInteger(entry) && entry >= 1) {
          ids.add(entry);
        }
      }
    }
    return ids;
  }
  const actorsFile = env.TRUSTED_ACTORS_FILE?.trim();
  if (!actorsFile) {
    return ids;
  }
  const rawDoc = JSON.parse(readFileSync(actorsFile, "utf8")) as {
    readonly version?: unknown;
    readonly actors?: readonly { readonly id?: unknown }[];
  };
  if (rawDoc?.version === 1 && Array.isArray(rawDoc.actors)) {
    for (const actor of rawDoc.actors) {
      if (typeof actor?.id === "number" && Number.isSafeInteger(actor.id) && actor.id >= 1) {
        ids.add(actor.id);
      }
    }
  }
  return ids;
}

export function buildUnblockOptionsJson(decision: MergeQueueEjectionDecision): string {
  if (decision.kind !== "unblock") {
    return "";
  }
  return JSON.stringify({
    "failed-run-id": String(decision.failedRunId),
    "failed-head-sha": decision.failedHeadSha,
    "trigger-event": decision.triggerEvent,
    "merge-group-base-sha": decision.mergeGroupBaseSha,
    "stale-base-sync": decision.staleBaseSync,
    "conflict-action": decision.conflictAction,
  });
}

function buildIgnoreOutput(
  prNumber: number,
  reason: "not-merge-group" | "non-failure-conclusion" | "invalid-queue-ref" | "pr-not-open" | "policy-disabled",
  detail: string,
): ClassifyEjectionCliOutput {
  return Object.freeze({
    decision: Object.freeze({ kind: "ignore", reason, prNumber, detail }),
    optionsJson: "",
  });
}

function resolvePolicy(env: ClassifyEjectionCliEnv, override?: MergeQueuePolicy): MergeQueuePolicy {
  if (override) {
    return override;
  }
  const configFile = env.PIPELINE_CONFIG_FILE?.trim();
  return configFile ? loadMergeQueuePolicyFile(configFile) : DEFAULT_MERGE_QUEUE_POLICY;
}

export async function evaluateMergeGroupEjectionCli(
  env: ClassifyEjectionCliEnv,
  deps: ClassifyEjectionCliDeps = {},
): Promise<ClassifyEjectionCliOutput> {
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  const wrEvent = (env.WR_EVENT ?? "").trim();
  const wrConclusion = (env.WR_CONCLUSION ?? "").trim();
  const wrHeadBranch = (env.WR_HEAD_BRANCH ?? "").trim();
  const wrHeadSha = (env.WR_HEAD_SHA ?? "").trim();
  const runId = parsePositiveInt(env.WR_RUN_ID);

  if (wrEvent !== "merge_group") {
    return buildIgnoreOutput(0, "not-merge-group", `workflow run event is "${wrEvent}"`);
  }
  if (!FAILURE_CONCLUSIONS.has(wrConclusion.toLowerCase())) {
    return buildIgnoreOutput(
      0,
      "non-failure-conclusion",
      `workflow run conclusion is "${wrConclusion}"`,
    );
  }
  const parsedRef = parseMergeQueueBranch(wrHeadBranch);
  if (!parsedRef) {
    return buildIgnoreOutput(
      0,
      "invalid-queue-ref",
      `head branch "${wrHeadBranch}" is not a valid gh-readonly-queue ref`,
    );
  }
  if (runId === null) {
    throw new Error("Missing or invalid WR_RUN_ID for merge_group classification");
  }

  const policy = resolvePolicy(env, deps.policy);
  if (!policy.unblock.enabled && !policy.releaseCircuitBreaker.enabled) {
    return buildIgnoreOutput(
      parsedRef.prNumber,
      "policy-disabled",
      "both merge-queue.unblock.enabled and merge-queue.release-circuit-breaker.enabled are false",
    );
  }

  const reader =
    deps.reader ??
    createGitHubQueueReader({
      repository,
      token: env.GH_TOKEN,
      apiUrl: env.GITHUB_API_URL || undefined,
    });

  const pr = await reader.readPullRequestQueueState(parsedRef.prNumber);
  if (!pr) {
    return buildIgnoreOutput(
      parsedRef.prNumber,
      "pr-not-open",
      `PR #${parsedRef.prNumber} not found`,
    );
  }

  const jobsResult = await reader.readWorkflowRunJobs(runId);
  const trustedActorIds = loadTrustedActorIdSet(env);
  const authorId = pr.author?.databaseId ?? null;
  const isCrossRepository =
    pr.isCrossRepository ||
    (repository.length > 0 &&
      (pr.headRepositoryFullName !== repository || pr.baseRepositoryFullName !== repository));

  const snapshot: MergeQueueEjectionSnapshot = Object.freeze({
    workflowRun: Object.freeze({
      runId,
      event: wrEvent,
      conclusion: wrConclusion,
      headBranch: wrHeadBranch,
      headSha: wrHeadSha,
      baseSha: parsedRef.baseSha,
      failedJobs: jobsResult.failedJobs,
      jobsTruncated: jobsResult.truncated,
    }),
    pullRequest: Object.freeze({
      number: pr.number,
      state: pr.state,
      isDraft: pr.isDraft,
      isCrossRepository,
      isInMergeQueue: pr.isInMergeQueue,
      headRefName: pr.headRefName,
      headRefOid: pr.headRefOid,
      baseRefName: pr.baseRefName,
      isTrustedAuthor: authorId !== null && trustedActorIds.has(authorId),
      labels: pr.labels,
      labelsTruncated: pr.labelsTruncated,
      files: pr.files,
      filesTruncated: pr.filesTruncated,
      removalEvents: pr.removalEvents,
    }),
  });

  const decision = classifyMergeQueueEjection(snapshot, policy);
  return Object.freeze({
    decision,
    optionsJson: buildUnblockOptionsJson(decision),
  });
}

export async function runClassifyEjectionCli(
  env: ClassifyEjectionCliEnv = process.env,
  deps: ClassifyEjectionCliDeps = {},
): Promise<number> {
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));
  const output = await evaluateMergeGroupEjectionCli(env, deps);
  writeStdout(`${JSON.stringify(output)}\n`);
  return 0;
}

if (process.argv[1]?.endsWith("run-classify-ejection.ts")) {
  runClassifyEjectionCli()
    .then((code) => {
      process.exitCode = code;
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`run-classify-ejection: ${message}\n`);
      process.exitCode = 1;
    });
}
