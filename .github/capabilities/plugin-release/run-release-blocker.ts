import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary } from "../../scripts/lib/step-runtime.mjs";
import type {
  BlockerIssuePort,
  CloseBlockerResult,
  PublishBlockerResult,
} from "../merge-queue/blocker-issue-publisher.ts";
import { createBlockerIssuePublisher } from "../merge-queue/blocker-issue-publisher.ts";
import type { PipelineMergeQueueConfig } from "../merge-queue/config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY, loadPipelineMergeQueueConfig } from "../merge-queue/config.ts";
import type { GitHubClient } from "../merge-queue/github-queue-reader.ts";
import { resolveGitHubClient, splitRepository } from "../merge-queue/github-queue-reader.ts";
import {
  RELEASE_BLOCKER_DEDUPE_KEY,
  STALE_RELEASE_PR_DEDUPE_KEY,
  renderCircuitBreakerStateMarker,
} from "./run-circuit-breaker.ts";

export interface TripBlockerPayload {
  readonly prNumber: number;
  readonly headSha: string;
  readonly trippedBaseSha: string;
  readonly reason: string;
  readonly actionableEjectionCount: number;
  readonly repeatedFailingChecks: readonly string[];
  readonly fileBlockerIssue: boolean;
  readonly detail: string;
}

export interface ReleaseBlockerCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly TRIPPED?: string | undefined;
  readonly TRIP_JSON?: string | undefined;
  readonly RELEASE_PR_FOUND?: string | undefined;
  readonly RELEASE_MERGED?: string | undefined;
  readonly MAIN_SHA?: string | undefined;
  readonly WORKFLOW_RUN_URL?: string | undefined;
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
}

export interface ReleaseBlockerCliDeps {
  readonly github?: GitHubClient | undefined;
  readonly blockerPublisher?: BlockerIssuePort | undefined;
  readonly config?: PipelineMergeQueueConfig | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

export type ReleaseBlockerCliOutcome =
  | { readonly mode: "noop"; readonly reason: string }
  | {
      readonly mode: "tripped";
      readonly publishResult: PublishBlockerResult;
    }
  | {
      readonly mode: "closed-resolved";
      readonly circuitBreakerClose: CloseBlockerResult;
      readonly staleReleaseClose: CloseBlockerResult;
    };

interface RawClosedPr {
  readonly number?: number;
  readonly merged_at?: string | null;
  readonly merge_commit_sha?: string | null;
  readonly head?: { readonly ref?: string } | null;
}

function resolvePipelineConfig(
  env: ReleaseBlockerCliEnv,
  override?: PipelineMergeQueueConfig,
): PipelineMergeQueueConfig {
  if (override) {
    return override;
  }
  const configFile = env.PIPELINE_CONFIG_FILE?.trim();
  if (configFile) {
    return loadPipelineMergeQueueConfig(configFile);
  }
  return Object.freeze({
    policy: DEFAULT_MERGE_QUEUE_POLICY,
    issueFieldIds: Object.freeze({}),
    selfMergingAppIds: Object.freeze([]),
  });
}

export function parseTripPayload(rawJson: string): TripBlockerPayload {
  const parsed = JSON.parse(rawJson) as Partial<TripBlockerPayload> | null;
  if (!parsed || typeof parsed !== "object") {
    throw new Error("TRIP_JSON must be a JSON object");
  }
  if (typeof parsed.prNumber !== "number" || !Number.isSafeInteger(parsed.prNumber) || parsed.prNumber < 1) {
    throw new Error("TRIP_JSON.prNumber must be a positive integer");
  }
  return Object.freeze({
    prNumber: parsed.prNumber,
    headSha: String(parsed.headSha ?? ""),
    trippedBaseSha: String(parsed.trippedBaseSha ?? ""),
    reason: String(parsed.reason ?? ""),
    actionableEjectionCount: Number(parsed.actionableEjectionCount ?? 0),
    repeatedFailingChecks: Object.freeze(
      Array.isArray(parsed.repeatedFailingChecks) ? parsed.repeatedFailingChecks.map(String) : [],
    ),
    fileBlockerIssue:
      typeof parsed.fileBlockerIssue === "boolean" ? parsed.fileBlockerIssue : true,
    detail: String(parsed.detail ?? ""),
  });
}

export function renderReleaseBlockerBody(payload: TripBlockerPayload, runUrl: string): string {
  const stateMarker = renderCircuitBreakerStateMarker(payload.trippedBaseSha, payload.headSha);
  const lines = [
    stateMarker,
    "",
    `The \`release/plugins\` circuit breaker tripped for release PR #${payload.prNumber} and paused further re-enqueues/rebuilds until \`main\` advances past \`${payload.trippedBaseSha.slice(0, 12)}\`.`,
    "",
    `- **Trip reason:** \`${payload.reason}\``,
    `- **Release PR:** #${payload.prNumber}`,
    `- **Tripped head SHA:** \`${payload.headSha}\``,
    `- **Tripped main base SHA:** \`${payload.trippedBaseSha}\``,
    `- **Actionable ejections on head:** ${payload.actionableEjectionCount}`,
  ];
  if (payload.repeatedFailingChecks.length > 0) {
    lines.push(
      `- **Repeated failing check(s):** ${payload.repeatedFailingChecks.map((name) => `\`${name}\``).join(", ")}`,
    );
  }
  if (runUrl) {
    lines.push(`- **Workflow run:** ${runUrl}`);
  }
  if (payload.detail) {
    lines.push("", payload.detail);
  }
  return lines.join("\n");
}

async function verifyLatestReleasePrMerged(
  github: GitHubClient,
  repository: string,
  releasePrFoundBeforeBuild: boolean,
): Promise<{ readonly merged: boolean; readonly prNumber: number | null }> {
  const [owner, repo] = splitRepository(repository);
  const closedPrs = (await github(
    "GET",
    `/repos/${owner}/${repo}/pulls?state=closed&head=${encodeURIComponent(`${owner}:release/plugins`)}&base=main&sort=created&direction=desc&per_page=10`,
  )) as readonly RawClosedPr[] | null;
  const latest = Array.isArray(closedPrs)
    ? [...closedPrs]
        .filter((pr) => typeof pr?.number === "number" && Number.isSafeInteger(pr.number))
        .sort((left, right) => Number(right.number ?? 0) - Number(left.number ?? 0))[0]
    : undefined;
  if (
    !latest ||
    typeof latest.number !== "number" ||
    typeof latest.merged_at !== "string" ||
    latest.merged_at.length === 0
  ) {
    return { merged: false, prNumber: null };
  }

  const openPrs = (await github(
    "GET",
    `/repos/${owner}/${repo}/pulls?state=open&head=${encodeURIComponent(`${owner}:release/plugins`)}&base=main&per_page=5`,
  )) as readonly RawClosedPr[] | null;
  const openList = Array.isArray(openPrs) ? openPrs : [];
  if (openList.length === 0) {
    return { merged: true, prNumber: latest.number };
  }
  const latestClosedNumber = latest.number;
  const onlySuccessorOpenedByBuild =
    !releasePrFoundBeforeBuild &&
    openList.every((pr) => typeof pr?.number === "number" && pr.number > latestClosedNumber);
  if (onlySuccessorOpenedByBuild) {
    return { merged: true, prNumber: latestClosedNumber };
  }
  return { merged: false, prNumber: null };
}

async function handleTrippedReleaseBlocker(
  env: ReleaseBlockerCliEnv,
  publisher: BlockerIssuePort,
  blockerPolicy: PipelineMergeQueueConfig["policy"]["releaseCircuitBreaker"]["blockerIssue"],
): Promise<ReleaseBlockerCliOutcome> {
  const rawTrip = (env.TRIP_JSON ?? "").trim();
  if (!rawTrip) {
    throw new Error("TRIPPED=true requires TRIP_JSON");
  }
  const payload = parseTripPayload(rawTrip);
  if (!payload.fileBlockerIssue) {
    return Object.freeze({
      mode: "noop",
      reason: "blocker-issue-disabled",
    });
  }
  const runUrl = (env.WORKFLOW_RUN_URL ?? "").trim();
  const stateMarker = renderCircuitBreakerStateMarker(payload.trippedBaseSha, payload.headSha);
  const publishResult = await publisher.publishBlocker(
    {
      dedupeKey: RELEASE_BLOCKER_DEDUPE_KEY,
      title: `Release PR #${payload.prNumber} (release/plugins) blocked: ${payload.reason}`,
      body: renderReleaseBlockerBody(payload, runUrl),
      fingerprint: `${payload.trippedBaseSha}:${payload.headSha}:${payload.reason}`,
      updateComment: `${stateMarker}\n\nCircuit breaker remains tripped for release PR #${payload.prNumber} on base \`${payload.trippedBaseSha.slice(0, 12)}\` (reason: \`${payload.reason}\`).${runUrl ? ` Run: ${runUrl}` : ""}`,
      syncBody: true,
    },
    blockerPolicy,
  );
  return Object.freeze({
    mode: "tripped",
    publishResult,
  });
}

async function handleResolvedReleaseBlocker(
  env: ReleaseBlockerCliEnv,
  github: GitHubClient,
  publisher: BlockerIssuePort,
  blockerPolicy: PipelineMergeQueueConfig["policy"]["releaseCircuitBreaker"]["blockerIssue"],
): Promise<ReleaseBlockerCliOutcome> {
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  let merged = env.RELEASE_MERGED === "true";
  let mergedPrNumber: number | null = null;
  if (!merged) {
    const check = await verifyLatestReleasePrMerged(
      github,
      repository,
      env.RELEASE_PR_FOUND !== "false",
    );
    merged = check.merged;
    mergedPrNumber = check.prNumber;
  }
  if (!merged) {
    return Object.freeze({
      mode: "noop",
      reason: "release-pr-not-merged",
    });
  }
  const mainSha = (env.MAIN_SHA ?? "").trim();
  const prRef = mergedPrNumber !== null ? ` (#${mergedPrNumber})` : "";
  const shaNote = mainSha ? ` at \`main\` \`${mainSha.slice(0, 12)}\`` : "";
  const resolutionComment = `Resolved automatically: \`release/plugins\` pull request${prRef} merged cleanly${shaNote}.`;
  const circuitBreakerClose = await publisher.closeResolvedBlocker(
    { dedupeKey: RELEASE_BLOCKER_DEDUPE_KEY, resolutionComment },
    blockerPolicy,
  );
  const staleReleaseClose = await publisher.closeResolvedBlocker(
    { dedupeKey: STALE_RELEASE_PR_DEDUPE_KEY, resolutionComment },
    blockerPolicy,
  );
  return Object.freeze({
    mode: "closed-resolved",
    circuitBreakerClose,
    staleReleaseClose,
  });
}

function renderReleaseBlockerSummary(outcome: ReleaseBlockerCliOutcome): string {
  const lines = ["### Release Publish Plugins: Release Blocker", ""];
  if (outcome.mode === "tripped") {
    const issueRef = outcome.publishResult.issueNumber
      ? ` (#${outcome.publishResult.issueNumber})`
      : "";
    lines.push(
      `- **Mode:** \`tripped\``,
      `- **Blocker issue:** ${outcome.publishResult.action}${issueRef}`,
    );
  } else if (outcome.mode === "closed-resolved") {
    const cbClosed =
      outcome.circuitBreakerClose.closedIssues.length > 0
        ? outcome.circuitBreakerClose.closedIssues.map((n) => `#${n}`).join(", ")
        : outcome.circuitBreakerClose.action;
    const staleClosed =
      outcome.staleReleaseClose.closedIssues.length > 0
        ? outcome.staleReleaseClose.closedIssues.map((n) => `#${n}`).join(", ")
        : outcome.staleReleaseClose.action;
    lines.push(
      "- **Mode:** `closed-resolved`",
      `- **Circuit breaker blockers:** ${cbClosed}`,
      `- **Stale release PR blockers:** ${staleClosed}`,
    );
  } else {
    lines.push("- **Mode:** `noop`", `- **Reason:** \`${outcome.reason}\``);
  }
  return lines.join("\n");
}

export async function runReleaseBlockerCli(
  env: ReleaseBlockerCliEnv = process.env,
  deps: ReleaseBlockerCliDeps = {},
): Promise<ReleaseBlockerCliOutcome> {
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  const loaded = resolvePipelineConfig(env, deps.config);
  const blockerPolicy = loaded.policy.releaseCircuitBreaker.blockerIssue;
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));

  const github = resolveGitHubClient({
    repository,
    github: deps.github,
    token: env.GH_TOKEN,
    apiUrl: env.GITHUB_API_URL || undefined,
  });
  const publisher =
    deps.blockerPublisher ??
    createBlockerIssuePublisher({
      repository,
      github,
      workStatusFieldId: loaded.issueFieldIds.workStatusFieldId,
      priorityFieldId: loaded.issueFieldIds.priorityFieldId,
    });

  let outcome: ReleaseBlockerCliOutcome;
  if (env.TRIPPED === "true") {
    outcome = await handleTrippedReleaseBlocker(env, publisher, blockerPolicy);
  } else if (env.RELEASE_MERGED === "true" || env.RELEASE_PR_FOUND === "false") {
    outcome = await handleResolvedReleaseBlocker(env, github, publisher, blockerPolicy);
  } else {
    outcome = Object.freeze({
      mode: "noop",
      reason: "no-blocker-action-needed",
    });
  }

  appendSummary(renderReleaseBlockerSummary(outcome), env.GITHUB_STEP_SUMMARY);
  writeStdout(`${JSON.stringify(outcome)}\n`);
  return outcome;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runReleaseBlockerCli()
    .then(() => {
      process.exitCode = 0;
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`run-release-blocker: ${message}\n`);
      process.exitCode = 1;
    });
}
