import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";

import type {
  BlockerIssuePort,
  CloseBlockerResult,
  PublishBlockerResult,
} from "./blocker-issue-publisher.ts";
import { createBlockerIssuePublisher } from "./blocker-issue-publisher.ts";
import type { MergeQueueRemovalEvent } from "./classify-ejection.ts";
import type { MergeQueuePolicy, PipelineMergeQueueConfig } from "./config.ts";
import {
  DEFAULT_MERGE_QUEUE_POLICY,
  loadPipelineMergeQueueConfig,
  matchesOwnedBranchPrefix,
} from "./config.ts";
import type {
  EscalateStrandedPrIntent,
  FileBlockerIssueIntent,
  OpenReleasePrHealth,
  StrandedPrCandidate,
  UnconsumedFragmentHealth,
  WatchdogEvaluation,
  WatchdogHealthInput,
} from "./evaluate-queue-health.ts";
import { evaluateWatchdogFindings } from "./evaluate-queue-health.ts";
import type {
  MergeQueueSnapshotReader,
  PullRequestQueueRecord,
} from "./github-queue-reader.ts";
import { createGitHubQueueReader } from "./github-queue-reader.ts";
import type { EscalatePrResult, PrEscalationPort } from "./pr-escalation-publisher.ts";
import { createPrEscalationPublisher } from "./pr-escalation-publisher.ts";
import { loadTrustedActorIdSet } from "./run-classify-ejection.ts";

export interface WatchMergeQueueCliEnv {
  readonly GITHUB_REPOSITORY?: string | undefined;
  readonly GH_TOKEN?: string | undefined;
  readonly GITHUB_API_URL?: string | undefined;
  readonly PIPELINE_CONFIG_FILE?: string | undefined;
  readonly TRUSTED_ACTORS_FILE?: string | undefined;
  readonly TRUSTED_ACTOR_IDS_JSON?: string | undefined;
  readonly DRY_RUN?: string | undefined;
  readonly REPO_ROOT?: string | undefined;
  readonly RELEASE_BRANCH?: string | undefined;
  readonly DEFAULT_BRANCH?: string | undefined;
  readonly WORKFLOW_RUN_URL?: string | undefined;
}

export interface WatchMergeQueueCliDeps {
  readonly reader?: MergeQueueSnapshotReader | undefined;
  readonly blockerPublisher?: BlockerIssuePort | undefined;
  readonly escalationPublisher?: PrEscalationPort | undefined;
  readonly config?: PipelineMergeQueueConfig | undefined;
  readonly now?: (() => Date) | undefined;
  readonly oldestFragment?: UnconsumedFragmentHealth | null | undefined;
  readonly readFileCommitTimestamp?: ((repoRoot: string, relativePath: string) => string | null) | undefined;
  readonly writeStdout?: ((text: string) => void) | undefined;
}

export interface WatchMergeQueueReport {
  readonly dryRun: boolean;
  readonly enabled: boolean;
  readonly evaluatedAt: string;
  readonly evaluation: WatchdogEvaluation;
  readonly publishedBlockers: readonly {
    readonly dedupeKey: string;
    readonly result: PublishBlockerResult;
  }[];
  readonly escalatedPrs: readonly EscalatePrResult[];
  readonly closedFragmentBlocker: CloseBlockerResult | null;
}

const DEFAULT_RELEASE_BRANCH = "release/plugins";
const ACTIONABLE_BUMP_RE = /^bump:\s*(major|minor|patch)\s*$/imu;
const FRONTMATTER_RE = /^---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/u;

function defaultReadFileCommitTimestamp(repoRoot: string, relativePath: string): string | null {
  try {
    const added = execFileSync(
      "git",
      ["-C", repoRoot, "log", "--diff-filter=A", "--format=%cI", "-n", "1", "--", relativePath],
      { encoding: "utf8" },
    ).trim();
    if (added) {
      return added;
    }
    const latest = execFileSync(
      "git",
      ["-C", repoRoot, "log", "--format=%cI", "-n", "1", "--", relativePath],
      { encoding: "utf8" },
    ).trim();
    return latest || null;
  } catch {
    return null;
  }
}

export function isActionableFragmentContent(markdown: string): boolean {
  const match = FRONTMATTER_RE.exec(markdown);
  if (!match?.[1]) {
    return false;
  }
  return ACTIONABLE_BUMP_RE.test(match[1]);
}

export function findOldestActionableFragment(
  repoRoot: string,
  readTimestamp: (repoRoot: string, relativePath: string) => string | null = defaultReadFileCommitTimestamp,
): UnconsumedFragmentHealth | null {
  const changesDir = path.join(repoRoot, ".changes");
  if (!existsSync(changesDir)) {
    return null;
  }
  let oldest: { readonly path: string; readonly createdAt: string; readonly ms: number } | null = null;
  const subdirs = readdirSync(changesDir, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort();

  for (const subdir of subdirs) {
    const subdirPath = path.join(changesDir, subdir);
    const files = readdirSync(subdirPath, { withFileTypes: true })
      .filter((entry) => entry.isFile() && entry.name.endsWith(".md") && entry.name !== "README.md")
      .map((entry) => entry.name)
      .sort();
    for (const file of files) {
      const fullPath = path.join(subdirPath, file);
      const content = readFileSync(fullPath, "utf8");
      if (!isActionableFragmentContent(content)) {
        continue;
      }
      const relativePath = `.changes/${subdir}/${file}`;
      const createdAt = readTimestamp(repoRoot, relativePath);
      if (!createdAt) {
        continue;
      }
      const ms = Date.parse(createdAt);
      if (Number.isNaN(ms)) {
        continue;
      }
      if (oldest === null || ms < oldest.ms) {
        oldest = { path: relativePath, createdAt, ms };
      }
    }
  }
  return oldest ? Object.freeze({ path: oldest.path, createdAt: oldest.createdAt }) : null;
}

function findLatestRemovalForHead(
  events: readonly MergeQueueRemovalEvent[],
  headSha: string,
): MergeQueueRemovalEvent | null {
  const normalizedHead = headSha.trim().toLowerCase();
  const matching = events.filter(
    (event) =>
      event.beforeCommitOid === null ||
      event.beforeCommitOid.trim().toLowerCase() === normalizedHead,
  );
  if (matching.length === 0) {
    return null;
  }
  let latest = matching[0];
  let latestMs = Date.parse(latest.createdAt);
  for (let index = 1; index < matching.length; index += 1) {
    const candidate = matching[index];
    const candidateMs = Date.parse(candidate.createdAt);
    if (Number.isNaN(latestMs) || (!Number.isNaN(candidateMs) && candidateMs >= latestMs)) {
      latest = candidate;
      latestMs = candidateMs;
    }
  }
  return latest;
}

export function buildWatchdogHealthInput(
  openPrs: readonly PullRequestQueueRecord[],
  trustedActorIds: ReadonlySet<number>,
  policy: MergeQueuePolicy,
  options: {
    readonly repository: string;
    readonly releaseBranch: string;
    readonly oldestUnconsumedFragment: UnconsumedFragmentHealth | null;
  },
): WatchdogHealthInput {
  const actionableReasons = new Set(
    policy.actionableRemovalReasons.map((reason) => reason.trim().toLowerCase()),
  );
  let openReleasePr: OpenReleasePrHealth | null = null;
  const ejectedRegularPrs: StrandedPrCandidate[] = [];

  for (const pr of openPrs) {
    const isCrossRepo =
      pr.isCrossRepository ||
      (options.repository.length > 0 &&
        (pr.headRepositoryFullName !== options.repository ||
          pr.baseRepositoryFullName !== options.repository));

    if (!isCrossRepo && pr.headRefName === options.releaseBranch && openReleasePr === null) {
      const normalizedHead = pr.headRefOid.trim().toLowerCase();
      const headActionableRemovals = pr.removalEvents.filter(
        (event) =>
          (event.beforeCommitOid === null ||
            event.beforeCommitOid.trim().toLowerCase() === normalizedHead) &&
          actionableReasons.has(event.reason.trim().toLowerCase()),
      );
      const latestRemoval = findLatestRemovalForHead(pr.removalEvents, pr.headRefOid);
      openReleasePr = Object.freeze({
        number: pr.number,
        headRefName: pr.headRefName,
        headSha: pr.headRefOid,
        createdAt: pr.createdAt,
        updatedAt: pr.updatedAt,
        isInMergeQueue: pr.isInMergeQueue,
        mergeable: pr.mergeable,
        labels: pr.labels,
        labelsTruncated: pr.labelsTruncated,
        ejectionCountOnHead: headActionableRemovals.length,
        lastRemovalReason: latestRemoval?.reason ?? null,
      });
      continue;
    }

    if (matchesOwnedBranchPrefix(pr.headRefName, policy.ownedBranchPrefixes)) {
      continue;
    }

    const latestRemoval = findLatestRemovalForHead(pr.removalEvents, pr.headRefOid);
    if (!latestRemoval) {
      continue;
    }
    const authorId = pr.author?.databaseId ?? null;
    ejectedRegularPrs.push(
      Object.freeze({
        number: pr.number,
        headRefName: pr.headRefName,
        headSha: pr.headRefOid,
        isInMergeQueue: pr.isInMergeQueue,
        isDraft: pr.isDraft,
        isCrossRepository: isCrossRepo,
        isTrustedAuthor: authorId !== null && trustedActorIds.has(authorId),
        mergeable: pr.mergeable,
        labels: pr.labels,
        labelsTruncated: pr.labelsTruncated,
        lastRemovedAt: latestRemoval.createdAt,
        lastRemovalReason: latestRemoval.reason,
      }),
    );
  }

  return Object.freeze({
    openReleasePr,
    oldestUnconsumedFragment: options.oldestUnconsumedFragment,
    ejectedRegularPrs: Object.freeze(ejectedRegularPrs),
  });
}

function renderWatchdogBlockerBody(intent: FileBlockerIssueIntent, runUrl: string): string {
  const lines = [
    intent.summary,
    "",
    `- **Cause:** \`${intent.cause}\``,
    `- **Observed age:** ${intent.ageHours}h (threshold: ${intent.thresholdHours}h)`,
  ];
  if (intent.prNumber !== undefined) {
    lines.push(`- **Pull request:** #${intent.prNumber}`);
  }
  if (intent.fragmentPath) {
    lines.push(`- **Oldest fragment:** \`${intent.fragmentPath}\``);
  }
  if (runUrl) {
    lines.push(`- **Watchdog run:** ${runUrl}`);
  }
  return lines.join("\n");
}

function renderStrandedPrBody(intent: EscalateStrandedPrIntent, runUrl: string): string {
  const lines = [
    "### Merge-Queue Watchdog: Pull Request Stranded",
    "",
    intent.detail,
    "",
    `- **Branch:** \`${intent.headRefName}\``,
    `- **Head commit:** \`${intent.headSha}\``,
    `- **Queue removal reason:** \`${intent.removalReason}\``,
  ];
  if (runUrl) {
    lines.push(`- **Watchdog run:** ${runUrl}`);
  }
  lines.push(
    "",
    "No automatic recovery completed within the configured grace window. Review the failure or conflict and re-queue once resolved.",
  );
  return lines.join("\n");
}

function resolvePipelineConfig(
  env: WatchMergeQueueCliEnv,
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

export async function runWatchMergeQueueCli(
  env: WatchMergeQueueCliEnv = process.env,
  deps: WatchMergeQueueCliDeps = {},
): Promise<WatchMergeQueueReport> {
  const loaded = resolvePipelineConfig(env, deps.config);
  const policy = loaded.policy;
  const now = deps.now ? deps.now() : new Date();
  const dryRun = (env.DRY_RUN ?? "").trim().toLowerCase() === "true";
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));

  if (!policy.watchdog.enabled) {
    const disabledEval = evaluateWatchdogFindings(
      { openReleasePr: null, oldestUnconsumedFragment: null, ejectedRegularPrs: [] },
      policy,
      now,
    );
    const report: WatchMergeQueueReport = Object.freeze({
      dryRun,
      enabled: false,
      evaluatedAt: disabledEval.evaluatedAt,
      evaluation: disabledEval,
      publishedBlockers: Object.freeze([]),
      escalatedPrs: Object.freeze([]),
      closedFragmentBlocker: null,
    });
    writeStdout(`${JSON.stringify(report)}\n`);
    return report;
  }

  const repository = (env.GITHUB_REPOSITORY ?? "").trim();
  const defaultBranch = (env.DEFAULT_BRANCH ?? "main").trim();
  const releaseBranch = (env.RELEASE_BRANCH ?? DEFAULT_RELEASE_BRANCH).trim();
  const repoRoot = (env.REPO_ROOT ?? process.cwd()).trim();
  const runUrl = (env.WORKFLOW_RUN_URL ?? "").trim();

  const reader =
    deps.reader ??
    createGitHubQueueReader({
      repository,
      token: env.GH_TOKEN,
      apiUrl: env.GITHUB_API_URL || undefined,
    });

  const openPrLimit = 100;
  const listedPrs = await reader.listOpenPullRequestsWithQueueState({
    baseBranch: defaultBranch,
    limit: openPrLimit,
  });
  const hasReleasePr = listedPrs.some(
    (pr) =>
      pr.headRefName === releaseBranch &&
      !pr.isCrossRepository &&
      (repository.length === 0 ||
        (pr.headRepositoryFullName === repository && pr.baseRepositoryFullName === repository)),
  );
  let openPrs: readonly PullRequestQueueRecord[] = listedPrs;
  if (!hasReleasePr && listedPrs.length >= openPrLimit) {
    const releasePrs = await reader.listOpenPullRequestsWithQueueState({
      headBranch: releaseBranch,
      baseBranch: defaultBranch,
      limit: 5,
    });
    if (releasePrs.length > 0) {
      const seenNumbers = new Set(listedPrs.map((pr) => pr.number));
      openPrs = Object.freeze([
        ...listedPrs,
        ...releasePrs.filter((pr) => !seenNumbers.has(pr.number)),
      ]);
    }
  }
  const trustedActorIds = loadTrustedActorIdSet(env);
  const oldestUnconsumedFragment =
    deps.oldestFragment !== undefined
      ? deps.oldestFragment
      : findOldestActionableFragment(repoRoot, deps.readFileCommitTimestamp);

  const healthInput = buildWatchdogHealthInput(openPrs, trustedActorIds, policy, {
    repository,
    releaseBranch,
    oldestUnconsumedFragment,
  });
  const evaluation = evaluateWatchdogFindings(healthInput, policy, now);

  const publishedBlockers: { readonly dedupeKey: string; readonly result: PublishBlockerResult }[] =
    [];
  const escalatedPrs: EscalatePrResult[] = [];
  let closedFragmentBlocker: CloseBlockerResult | null = null;

  if (!dryRun) {
    const blockerPublisher =
      deps.blockerPublisher ??
      createBlockerIssuePublisher({
        repository,
        token: env.GH_TOKEN,
        apiUrl: env.GITHUB_API_URL || undefined,
        defaultBranch,
        workStatusFieldId: loaded.issueFieldIds.workStatusFieldId,
        priorityFieldId: loaded.issueFieldIds.priorityFieldId,
      });
    const escalationPublisher =
      deps.escalationPublisher ??
      createPrEscalationPublisher({
        repository,
        token: env.GH_TOKEN,
        apiUrl: env.GITHUB_API_URL || undefined,
        escalationLabel: policy.unblock.escalationLabel,
      });

    for (const intent of evaluation.intents) {
      if (intent.kind === "FileBlockerIssue") {
        const fingerprint =
          intent.cause === "stale-release-pr"
            ? `${intent.cause}:${intent.prNumber ?? 0}:${healthInput.openReleasePr?.headSha ?? ""}`
            : `${intent.cause}:${intent.fragmentPath ?? ""}`;
        const result = await blockerPublisher.publishBlocker(
          {
            dedupeKey: intent.dedupeKey,
            title: intent.title,
            body: renderWatchdogBlockerBody(intent, runUrl),
            fingerprint,
            updateComment: `${intent.summary}${runUrl ? ` Watchdog run: ${runUrl}` : ""}`,
          },
          policy.releaseCircuitBreaker.blockerIssue,
        );
        publishedBlockers.push(Object.freeze({ dedupeKey: intent.dedupeKey, result }));
      } else {
        const prRecord = openPrs.find((entry) => entry.number === intent.prNumber);
        const result = await escalationPublisher.escalatePr({
          prNumber: intent.prNumber,
          dedupeKey: "merge-queue-stranded-pr",
          body: renderStrandedPrBody(intent, runUrl),
          fingerprint: `${intent.headSha}:${intent.removalReason}`,
          existingLabels: prRecord?.labels,
          label: policy.unblock.escalationLabel,
        });
        escalatedPrs.push(result);
      }
    }

    const fragmentResolved =
      oldestUnconsumedFragment === null ||
      evaluation.skipped.some(
        (entry) =>
          entry.subject === `fragment:${oldestUnconsumedFragment.path}` &&
          entry.reason === "within-age-threshold",
      );
    if (fragmentResolved) {
      const resolutionComment =
        oldestUnconsumedFragment === null
          ? "Resolved automatically: no unconsumed release changelog fragments remain on `main`."
          : `Resolved automatically: oldest unconsumed release changelog fragment (\`${oldestUnconsumedFragment.path}\`) is now within the ${policy.watchdog.unconsumedFragmentMaxAgeHours}h threshold.`;
      closedFragmentBlocker = await blockerPublisher.closeResolvedBlocker(
        {
          dedupeKey: "stale-unconsumed-fragment",
          resolutionComment,
        },
        policy.releaseCircuitBreaker.blockerIssue,
      );
    }
  }

  const report: WatchMergeQueueReport = Object.freeze({
    dryRun,
    enabled: true,
    evaluatedAt: evaluation.evaluatedAt,
    evaluation,
    publishedBlockers: Object.freeze(publishedBlockers),
    escalatedPrs: Object.freeze(escalatedPrs),
    closedFragmentBlocker,
  });
  writeStdout(`${JSON.stringify(report)}\n`);
  return report;
}

if (process.argv[1]?.endsWith("run-watch-merge-queue.ts")) {
  runWatchMergeQueueCli()
    .then(() => {
      process.exitCode = 0;
    })
    .catch((error: unknown) => {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`run-watch-merge-queue: ${message}\n`);
      process.exitCode = 1;
    });
}
