import { execFileSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { appendSummary } from "../../scripts/lib/step-runtime.mjs";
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
  readonly GITHUB_STEP_SUMMARY?: string | undefined;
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

interface FragmentCandidate {
  readonly path: string;
  readonly createdAt: string;
  readonly ms: number;
}

function listActionableFragmentCandidates(changesDir: string): readonly {
  readonly subdir: string;
  readonly file: string;
  readonly fullPath: string;
}[] {
  const subdirs = readdirSync(changesDir, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort();
  const candidates: { readonly subdir: string; readonly file: string; readonly fullPath: string }[] =
    [];
  for (const subdir of subdirs) {
    const subdirPath = path.join(changesDir, subdir);
    const files = readdirSync(subdirPath, { withFileTypes: true })
      .filter((entry) => entry.isFile() && entry.name.endsWith(".md") && entry.name !== "README.md")
      .map((entry) => entry.name)
      .sort();
    for (const file of files) {
      candidates.push({ subdir, file, fullPath: path.join(subdirPath, file) });
    }
  }
  return candidates;
}

function readActionableFragmentCandidate(
  repoRoot: string,
  entry: { readonly subdir: string; readonly file: string; readonly fullPath: string },
  readTimestamp: (repoRoot: string, relativePath: string) => string | null,
): FragmentCandidate | null {
  const content = readFileSync(entry.fullPath, "utf8");
  if (!isActionableFragmentContent(content)) {
    return null;
  }
  const relativePath = `.changes/${entry.subdir}/${entry.file}`;
  const createdAt = readTimestamp(repoRoot, relativePath);
  if (!createdAt) {
    return null;
  }
  const ms = Date.parse(createdAt);
  if (Number.isNaN(ms)) {
    return null;
  }
  return { path: relativePath, createdAt, ms };
}

export function findOldestActionableFragment(
  repoRoot: string,
  readTimestamp: (repoRoot: string, relativePath: string) => string | null = defaultReadFileCommitTimestamp,
): UnconsumedFragmentHealth | null {
  const changesDir = path.join(repoRoot, ".changes");
  if (!existsSync(changesDir)) {
    return null;
  }
  let oldest: FragmentCandidate | null = null;
  for (const entry of listActionableFragmentCandidates(changesDir)) {
    const candidate = readActionableFragmentCandidate(repoRoot, entry, readTimestamp);
    if (candidate !== null && (oldest === null || candidate.ms < oldest.ms)) {
      oldest = candidate;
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

function buildDisabledWatchdogReport(
  policy: MergeQueuePolicy,
  now: Date,
  dryRun: boolean,
): WatchMergeQueueReport {
  const disabledEval = evaluateWatchdogFindings(
    { openReleasePr: null, oldestUnconsumedFragment: null, ejectedRegularPrs: [] },
    policy,
    now,
  );
  return Object.freeze({
    dryRun,
    enabled: false,
    evaluatedAt: disabledEval.evaluatedAt,
    evaluation: disabledEval,
    publishedBlockers: Object.freeze([]),
    escalatedPrs: Object.freeze([]),
    closedFragmentBlocker: null,
  });
}

function isSameRepoReleasePr(
  pr: PullRequestQueueRecord,
  releaseBranch: string,
  repository: string,
): boolean {
  if (pr.headRefName !== releaseBranch || pr.isCrossRepository) {
    return false;
  }
  return (
    repository.length === 0 ||
    (pr.headRepositoryFullName === repository && pr.baseRepositoryFullName === repository)
  );
}

async function fetchOpenPullRequestsForWatchdog(
  reader: MergeQueueSnapshotReader,
  options: {
    readonly repository: string;
    readonly defaultBranch: string;
    readonly releaseBranch: string;
  },
): Promise<readonly PullRequestQueueRecord[]> {
  const openPrLimit = 100;
  const listedPrs = await reader.listOpenPullRequestsWithQueueState({
    baseBranch: options.defaultBranch,
    limit: openPrLimit,
  });
  const hasReleasePr = listedPrs.some((pr) =>
    isSameRepoReleasePr(pr, options.releaseBranch, options.repository),
  );
  if (hasReleasePr || listedPrs.length < openPrLimit) {
    return listedPrs;
  }
  const releasePrs = await reader.listOpenPullRequestsWithQueueState({
    headBranch: options.releaseBranch,
    baseBranch: options.defaultBranch,
    limit: 5,
  });
  if (releasePrs.length === 0) {
    return listedPrs;
  }
  const seenNumbers = new Set(listedPrs.map((pr) => pr.number));
  return Object.freeze([
    ...listedPrs,
    ...releasePrs.filter((pr) => !seenNumbers.has(pr.number)),
  ]);
}

interface WatchdogPublishContext {
  readonly blockerPublisher: BlockerIssuePort;
  readonly escalationPublisher: PrEscalationPort;
  readonly evaluation: WatchdogEvaluation;
  readonly healthInput: WatchdogHealthInput;
  readonly openPrs: readonly PullRequestQueueRecord[];
  readonly oldestUnconsumedFragment: UnconsumedFragmentHealth | null;
  readonly policy: MergeQueuePolicy;
  readonly runUrl: string;
}

async function publishWatchdogActions(ctx: WatchdogPublishContext): Promise<{
  readonly publishedBlockers: readonly {
    readonly dedupeKey: string;
    readonly result: PublishBlockerResult;
  }[];
  readonly escalatedPrs: readonly EscalatePrResult[];
  readonly closedFragmentBlocker: CloseBlockerResult | null;
}> {
  const publishedBlockers: { readonly dedupeKey: string; readonly result: PublishBlockerResult }[] =
    [];
  const escalatedPrs: EscalatePrResult[] = [];

  for (const intent of ctx.evaluation.intents) {
    if (intent.kind === "FileBlockerIssue") {
      const fingerprint =
        intent.cause === "stale-release-pr"
          ? `${intent.cause}:${intent.prNumber ?? 0}:${ctx.healthInput.openReleasePr?.headSha ?? ""}`
          : `${intent.cause}:${intent.fragmentPath ?? ""}`;
      const result = await ctx.blockerPublisher.publishBlocker(
        {
          dedupeKey: intent.dedupeKey,
          title: intent.title,
          body: renderWatchdogBlockerBody(intent, ctx.runUrl),
          fingerprint,
          updateComment: `${intent.summary}${ctx.runUrl ? ` Watchdog run: ${ctx.runUrl}` : ""}`,
        },
        ctx.policy.releaseCircuitBreaker.blockerIssue,
      );
      publishedBlockers.push(Object.freeze({ dedupeKey: intent.dedupeKey, result }));
    } else {
      const prRecord = ctx.openPrs.find((entry) => entry.number === intent.prNumber);
      const result = await ctx.escalationPublisher.escalatePr({
        prNumber: intent.prNumber,
        dedupeKey: "merge-queue-stranded-pr",
        body: renderStrandedPrBody(intent, ctx.runUrl),
        fingerprint: `${intent.headSha}:${intent.removalReason}`,
        existingLabels: prRecord?.labels,
        label: ctx.policy.unblock.escalationLabel,
      });
      escalatedPrs.push(result);
    }
  }

  const closedFragmentBlocker = await maybeCloseResolvedFragmentBlocker(ctx);
  return {
    publishedBlockers: Object.freeze(publishedBlockers),
    escalatedPrs: Object.freeze(escalatedPrs),
    closedFragmentBlocker,
  };
}

async function maybeCloseResolvedFragmentBlocker(
  ctx: WatchdogPublishContext,
): Promise<CloseBlockerResult | null> {
  const fragment = ctx.oldestUnconsumedFragment;
  const fragmentResolved =
    fragment === null ||
    ctx.evaluation.skipped.some(
      (entry) =>
        entry.subject === `fragment:${fragment.path}` && entry.reason === "within-age-threshold",
    );
  if (!fragmentResolved) {
    return null;
  }
  const resolutionComment =
    fragment === null
      ? "Resolved automatically: no unconsumed release changelog fragments remain on `main`."
      : `Resolved automatically: oldest unconsumed release changelog fragment (\`${fragment.path}\`) is now within the ${ctx.policy.watchdog.unconsumedFragmentMaxAgeHours}h threshold.`;
  return ctx.blockerPublisher.closeResolvedBlocker(
    {
      dedupeKey: "stale-unconsumed-fragment",
      resolutionComment,
    },
    ctx.policy.releaseCircuitBreaker.blockerIssue,
  );
}

interface ResolvedWatchdogOptions {
  readonly repository: string;
  readonly defaultBranch: string;
  readonly releaseBranch: string;
  readonly repoRoot: string;
  readonly runUrl: string;
  readonly dryRun: boolean;
}

function resolveWatchdogOptions(env: WatchMergeQueueCliEnv): ResolvedWatchdogOptions {
  return {
    repository: (env.GITHUB_REPOSITORY ?? "").trim(),
    defaultBranch: (env.DEFAULT_BRANCH ?? "main").trim(),
    releaseBranch: (env.RELEASE_BRANCH ?? DEFAULT_RELEASE_BRANCH).trim(),
    repoRoot: (env.REPO_ROOT ?? process.cwd()).trim(),
    runUrl: (env.WORKFLOW_RUN_URL ?? "").trim(),
    dryRun: (env.DRY_RUN ?? "").trim().toLowerCase() === "true",
  };
}

function resolveWatchdogPublishers(
  env: WatchMergeQueueCliEnv,
  deps: WatchMergeQueueCliDeps,
  loaded: PipelineMergeQueueConfig,
  options: ResolvedWatchdogOptions,
): { readonly blockerPublisher: BlockerIssuePort; readonly escalationPublisher: PrEscalationPort } {
  const apiUrl = env.GITHUB_API_URL || undefined;
  const blockerPublisher =
    deps.blockerPublisher ??
    createBlockerIssuePublisher({
      repository: options.repository,
      token: env.GH_TOKEN,
      apiUrl,
      defaultBranch: options.defaultBranch,
      workStatusFieldId: loaded.issueFieldIds.workStatusFieldId,
      priorityFieldId: loaded.issueFieldIds.priorityFieldId,
    });
  const escalationPublisher =
    deps.escalationPublisher ??
    createPrEscalationPublisher({
      repository: options.repository,
      token: env.GH_TOKEN,
      apiUrl,
      escalationLabel: loaded.policy.unblock.escalationLabel,
    });
  return { blockerPublisher, escalationPublisher };
}

function formatReleasePrLine(releasePr: OpenReleasePrHealth | null): string {
  if (!releasePr) {
    return "- **Release PR:** None open";
  }
  const queueState = releasePr.isInMergeQueue ? "in merge queue" : "not queued";
  return `- **Release PR:** #${releasePr.number} (${queueState}, ${releasePr.mergeable}, ${releasePr.ejectionCountOnHead} ejection(s) on head)`;
}

function formatWatchdogAlertLines(intents: WatchdogEvaluation["intents"]): readonly string[] {
  if (intents.length === 0) {
    return [];
  }
  return [
    "",
    "#### Alerts Raised",
    "",
    ...intents.map((intent) =>
      intent.kind === "FileBlockerIssue"
        ? `- \`${intent.cause}\`: ${intent.summary}`
        : `- \`stranded-pr\`: PR #${intent.prNumber} (${intent.detail})`,
    ),
  ];
}

function formatWatchdogActionLines(report: WatchMergeQueueReport): readonly string[] {
  const closedIssues = report.closedFragmentBlocker?.closedIssues ?? [];
  const entries: string[] = [
    ...report.publishedBlockers.map((entry) => {
      const issueRef = entry.result.issueNumber ? ` (#${entry.result.issueNumber})` : "";
      return `- Blocker \`${entry.dedupeKey}\`: ${entry.result.action}${issueRef}`;
    }),
    ...report.escalatedPrs.map(
      (pr) => `- Escalated PR #${pr.prNumber}: comment ${pr.commentAction} (label \`${pr.label}\`)`,
    ),
  ];
  if (closedIssues.length > 0) {
    entries.push(
      `- Closed resolved fragment blocker(s): ${closedIssues.map((n) => `#${n}`).join(", ")}`,
    );
  }
  return entries.length > 0 ? ["", "#### Actions Taken", "", ...entries] : [];
}

function renderWatchdogStepSummary(input: {
  readonly report: WatchMergeQueueReport;
  readonly openPrCount?: number | undefined;
  readonly healthInput?: WatchdogHealthInput | undefined;
}): string {
  const { report, openPrCount, healthInput } = input;
  const mode = report.dryRun ? "dry-run" : "live";
  if (!report.enabled) {
    return [
      "### Maintenance Monitor Signals: Merge Queue Watchdog",
      "",
      "- **Status:** Disabled (`watchdog.enabled = false`)",
      `- **Mode:** ${mode}`,
    ].join("\n");
  }
  const alerts = report.evaluation.intents.length;
  const status = alerts === 0 ? "Healthy (0 alerts)" : `${alerts} alert(s) raised`;
  const fragment = healthInput?.oldestUnconsumedFragment ?? null;
  const fragmentLine = fragment
    ? `- **Oldest actionable fragment:** \`${fragment.path}\` (since \`${fragment.createdAt}\`)`
    : "- **Oldest actionable fragment:** None";
  return [
    "### Maintenance Monitor Signals: Merge Queue Watchdog",
    "",
    `- **Status:** ${status}`,
    `- **Mode:** ${mode}`,
    `- **Open PRs evaluated:** ${openPrCount ?? 0}`,
    formatReleasePrLine(healthInput?.openReleasePr ?? null),
    fragmentLine,
    `- **Signals evaluated:** ${alerts} intent(s), ${report.evaluation.skipped.length} skipped`,
    ...formatWatchdogAlertLines(report.evaluation.intents),
    ...formatWatchdogActionLines(report),
  ].join("\n");
}

export async function runWatchMergeQueueCli(
  env: WatchMergeQueueCliEnv = process.env,
  deps: WatchMergeQueueCliDeps = {},
): Promise<WatchMergeQueueReport> {
  const loaded = resolvePipelineConfig(env, deps.config);
  const policy = loaded.policy;
  const now = deps.now ? deps.now() : new Date();
  const options = resolveWatchdogOptions(env);
  const writeStdout = deps.writeStdout ?? ((text) => process.stdout.write(text));

  if (!policy.watchdog.enabled) {
    const report = buildDisabledWatchdogReport(policy, now, options.dryRun);
    appendSummary(renderWatchdogStepSummary({ report }), env.GITHUB_STEP_SUMMARY);
    writeStdout(`${JSON.stringify(report)}\n`);
    return report;
  }

  const reader =
    deps.reader ??
    createGitHubQueueReader({
      repository: options.repository,
      token: env.GH_TOKEN,
      apiUrl: env.GITHUB_API_URL || undefined,
    });

  const openPrs = await fetchOpenPullRequestsForWatchdog(reader, options);
  const trustedActorIds = loadTrustedActorIdSet(env);
  const oldestUnconsumedFragment =
    deps.oldestFragment !== undefined
      ? deps.oldestFragment
      : findOldestActionableFragment(options.repoRoot, deps.readFileCommitTimestamp);

  const healthInput = buildWatchdogHealthInput(openPrs, trustedActorIds, policy, {
    repository: options.repository,
    releaseBranch: options.releaseBranch,
    oldestUnconsumedFragment,
  });
  const evaluation = evaluateWatchdogFindings(healthInput, policy, now);

  let publishedBlockers: WatchMergeQueueReport["publishedBlockers"] = Object.freeze([]);
  let escalatedPrs: WatchMergeQueueReport["escalatedPrs"] = Object.freeze([]);
  let closedFragmentBlocker: CloseBlockerResult | null = null;

  if (!options.dryRun) {
    const { blockerPublisher, escalationPublisher } = resolveWatchdogPublishers(
      env,
      deps,
      loaded,
      options,
    );
    const actions = await publishWatchdogActions({
      blockerPublisher,
      escalationPublisher,
      evaluation,
      healthInput,
      openPrs,
      oldestUnconsumedFragment,
      policy,
      runUrl: options.runUrl,
    });
    publishedBlockers = actions.publishedBlockers;
    escalatedPrs = actions.escalatedPrs;
    closedFragmentBlocker = actions.closedFragmentBlocker;
  }

  const report: WatchMergeQueueReport = Object.freeze({
    dryRun: options.dryRun,
    enabled: true,
    evaluatedAt: evaluation.evaluatedAt,
    evaluation,
    publishedBlockers,
    escalatedPrs,
    closedFragmentBlocker,
  });
  appendSummary(
    renderWatchdogStepSummary({ report, openPrCount: openPrs.length, healthInput }),
    env.GITHUB_STEP_SUMMARY,
  );
  writeStdout(`${JSON.stringify(report)}\n`);
  return report;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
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
