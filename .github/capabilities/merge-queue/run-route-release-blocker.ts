import process from "node:process";
import { pathToFileURL } from "node:url";

import type { BlockerIssuePort, PublishBlockerResult } from "./blocker-issue-publisher.ts";
import { createBlockerIssuePublisher } from "./blocker-issue-publisher.ts";
import type { PipelineMergeQueueConfig } from "./config.ts";
import { DEFAULT_MERGE_QUEUE_POLICY, loadPipelineMergeQueueConfig } from "./config.ts";
import type { GitHubClient } from "./github-queue-reader.ts";
import { resolveGitHubClient, splitRepository } from "./github-queue-reader.ts";

export interface RouteReleaseBlockerPayload {
  readonly prNumber: number;
  readonly headBranch: string;
  readonly headSha: string;
  readonly failedRunId: number;
  readonly failedHeadSha: string;
  readonly removalReason: string;
  readonly failingCheckNames: readonly string[];
  readonly detail: string;
}

export interface RouteReleaseBlockerCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly ROUTE_JSON?: string | undefined;
  readonly RELEASE_BRANCH?: string | undefined;
  readonly RELEASE_WORKFLOW?: string | undefined;
  readonly DEFAULT_BRANCH?: string | undefined;
  readonly WR_RUN_URL?: string | undefined;
}

export interface RouteReleaseBlockerCliDeps {
  readonly github?: GitHubClient | undefined;
  readonly blockerPublisher?: BlockerIssuePort | undefined;
  readonly config?: PipelineMergeQueueConfig | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

export type RouteReleaseBlockerResult =
  | {
      readonly action: "dispatched-release-workflow";
      readonly workflow: string;
      readonly prNumber: number;
      readonly headBranch: string;
    }
  | {
      readonly action: "published-blocker";
      readonly prNumber: number;
      readonly headBranch: string;
      readonly publishResult: PublishBlockerResult;
    };

const DEFAULT_RELEASE_BRANCH = "release/plugins";
const DEFAULT_RELEASE_WORKFLOW = "release-publish-plugins.yml";

export function parseRoutePayload(rawJson: string): RouteReleaseBlockerPayload {
  const parsed = JSON.parse(rawJson) as Partial<RouteReleaseBlockerPayload> | null;
  if (!parsed || typeof parsed !== "object") {
    throw new Error("ROUTE_JSON must be a JSON object");
  }
  if (typeof parsed.prNumber !== "number" || !Number.isSafeInteger(parsed.prNumber) || parsed.prNumber < 1) {
    throw new Error("ROUTE_JSON.prNumber must be a positive integer");
  }
  return Object.freeze({
    prNumber: parsed.prNumber,
    headBranch: String(parsed.headBranch ?? ""),
    headSha: String(parsed.headSha ?? ""),
    failedRunId: Number(parsed.failedRunId ?? 0),
    failedHeadSha: String(parsed.failedHeadSha ?? ""),
    removalReason: String(parsed.removalReason ?? ""),
    failingCheckNames: Object.freeze(
      Array.isArray(parsed.failingCheckNames) ? parsed.failingCheckNames.map(String) : [],
    ),
    detail: String(parsed.detail ?? ""),
  });
}

function resolvePipelineConfig(
  env: RouteReleaseBlockerCliEnv,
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

function renderOwnedBranchBlockerBody(
  payload: RouteReleaseBlockerPayload,
  runUrl: string,
): string {
  const lines = [
    `Owned branch PR #${payload.prNumber} (\`${payload.headBranch}\`) was ejected from the merge queue and routed away from \`unblock-pull-request\`.`,
    "",
    `- **Head commit:** \`${payload.headSha}\``,
    `- **Failed merge-group SHA:** \`${payload.failedHeadSha}\``,
    `- **Queue removal reason:** \`${payload.removalReason || "unknown"}\``,
  ];
  if (payload.failingCheckNames.length > 0) {
    lines.push(
      `- **Failing check(s):** ${payload.failingCheckNames.map((name) => `\`${name}\``).join(", ")}`,
    );
  }
  if (runUrl) {
    lines.push(`- **Failed merge-group run:** ${runUrl}`);
  }
  if (payload.detail) {
    lines.push("", payload.detail);
  }
  return lines.join("\n");
}

export async function runRouteReleaseBlockerCli(
  env: RouteReleaseBlockerCliEnv = process.env,
  deps: RouteReleaseBlockerCliDeps = {},
): Promise<RouteReleaseBlockerResult> {
  const rawJson = (env.ROUTE_JSON ?? "").trim();
  if (!rawJson) {
    throw new Error("Missing ROUTE_JSON");
  }
  const payload = parseRoutePayload(rawJson);
  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  const [owner, repo] = splitRepository(repository);
  const releaseBranch = (env.RELEASE_BRANCH ?? DEFAULT_RELEASE_BRANCH).trim();
  const releaseWorkflow = (env.RELEASE_WORKFLOW ?? DEFAULT_RELEASE_WORKFLOW).trim();
  const defaultBranch = (env.DEFAULT_BRANCH ?? "main").trim();
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));

  if (payload.headBranch === releaseBranch) {
    const github = resolveGitHubClient({
      repository,
      github: deps.github,
      token: env.GH_TOKEN,
      apiUrl: env.GITHUB_API_URL || undefined,
    });
    await github(
      "POST",
      `/repos/${owner}/${repo}/actions/workflows/${encodeURIComponent(releaseWorkflow)}/dispatches`,
      {
        ref: defaultBranch,
        inputs: { action: "merge" },
      },
    );
    const result: RouteReleaseBlockerResult = Object.freeze({
      action: "dispatched-release-workflow",
      workflow: releaseWorkflow,
      prNumber: payload.prNumber,
      headBranch: payload.headBranch,
    });
    writeStdout(`${JSON.stringify(result)}\n`);
    return result;
  }

  const loaded = resolvePipelineConfig(env, deps.config);
  const publisher =
    deps.blockerPublisher ??
    createBlockerIssuePublisher({
      repository,
      github: deps.github,
      token: env.GH_TOKEN,
      apiUrl: env.GITHUB_API_URL || undefined,
      defaultBranch,
      workStatusFieldId: loaded.issueFieldIds.workStatusFieldId,
      priorityFieldId: loaded.issueFieldIds.priorityFieldId,
    });

  const runUrl = (env.WR_RUN_URL ?? "").trim();
  const body = renderOwnedBranchBlockerBody(payload, runUrl);
  const publishResult = await publisher.publishBlocker(
    {
      dedupeKey: `owned-branch-ejection:${payload.headBranch}`,
      title: `Merge-queue ejection blocked owned branch ${payload.headBranch} (PR #${payload.prNumber})`,
      body,
      fingerprint: `${payload.headSha}:${payload.failedHeadSha}:${payload.removalReason}`,
      updateComment: `Repeated merge-queue ejection for PR #${payload.prNumber} (\`${payload.headBranch}\`) at \`${payload.headSha.slice(0, 12)}\` (${payload.removalReason}).${runUrl ? ` Run: ${runUrl}` : ""}`,
    },
    loaded.policy.releaseCircuitBreaker.blockerIssue,
  );
  const result: RouteReleaseBlockerResult = Object.freeze({
    action: "published-blocker",
    prNumber: payload.prNumber,
    headBranch: payload.headBranch,
    publishResult,
  });
  writeStdout(`${JSON.stringify(result)}\n`);
  return result;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  runRouteReleaseBlockerCli()
    .then(() => {
      process.exitCode = 0;
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`run-route-release-blocker: ${message}\n`);
      process.exitCode = 1;
    });
}
