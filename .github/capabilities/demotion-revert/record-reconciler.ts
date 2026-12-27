import { setOutputs } from "../../scripts/lib/step-runtime.mjs";
import type { RunContext } from "./confirm-and-judge.ts";
import {
  type PushRangeResult,
  readCommitMessage,
  readSubjectPr,
  runLiftTool,
} from "./git-push-reader.ts";
import { readAgentIdentity, readFilerRecords, readIssueComments } from "./github-records.ts";
import { queryMergeQueueEnqueuers } from "./github-runs.ts";
import { runGhCommand } from "./issue-publisher.ts";
import {
  canLookupMergeQueue,
  classifyMergeQueueResult,
  collectMergeQueuePrNumbers,
  type RangeCommitEntry,
} from "./range-attribution.ts";
import {
  buildFilerLogins,
  collectListedRevertCommits,
  decideExistingRecordAction,
  type ExistingRecord,
  filterFilerComments,
} from "./record-matcher.ts";
import { renderCanaryLiftComment, renderRevertRecord } from "./record-renderer.ts";
import {
  parseRevertReferences,
  type RevertCommitInput,
  type RevertCommitScan,
  scanCommitForReverts,
  selectFreshReverts,
} from "./revert-parser.ts";

export interface LoadedRecords {
  readonly configuredIdentity: string;
  readonly laneFiler: string;
  readonly ownRecords: ExistingRecord[];
  readonly records: ExistingRecord[];
}

export function createRecordLoader(ctx: RunContext): () => LoadedRecords {
  let cache: LoadedRecords | null = null;
  return () => {
    if (cache !== null) return cache;
    const configuredIdentity = readAgentIdentity(ctx.repo, ctx.env);
    const { filers, laneFiler } = buildFilerLogins(configuredIdentity);
    const ownResult = readFilerRecords(ctx.repo, filers[0] ?? "github-actions%5Bbot%5D", ctx.env);
    if (!ownResult.ok) {
      throw new Error("could not read workflow records");
    }
    const ownRecords = [...ownResult.records];
    const records = [...ownRecords];
    if (filers[1]) {
      const laneResult = readFilerRecords(ctx.repo, filers[1], ctx.env);
      if (laneResult.ok) {
        records.push(...laneResult.records);
      } else {
        ctx.write(
          `::warning::could not read ${laneFiler}'s records; matching this workflow's own records only`,
        );
      }
    }
    cache = { configuredIdentity, laneFiler, ownRecords, records };
    return cache;
  };
}

export function classifyMergeQueue(
  ctx: RunContext,
  loadRecords: () => LoadedRecords,
  range: readonly RangeCommitEntry[],
  explicitPrNumbers?: readonly number[],
): boolean {
  const loaded = loadRecords();
  const { prNumbers, missing } = collectMergeQueuePrNumbers({ explicitPrNumbers, range });
  if (!canLookupMergeQueue(loaded.configuredIdentity, missing)) {
    return true;
  }
  const gql = queryMergeQueueEnqueuers(ctx.repo, prNumbers, ctx.env);
  const classification = classifyMergeQueueResult({
    configuredIdentity: loaded.configuredIdentity,
    expectedCount: prNumbers.length,
    rateLimit: gql.rateLimit,
    nodes: gql.nodes,
  });
  if (classification.logLine) {
    ctx.write(classification.logLine);
  }
  return classification.lane;
}

function scanSinglePushedCommit(ctx: RunContext, commitSha: string): RevertCommitScan {
  let message = readCommitMessage(commitSha, ctx.env);
  if (!message && commitSha === ctx.runSha) {
    message = ctx.runCommitMessage;
  }
  const parsed = parseRevertReferences(message, ctx.repo);
  const resolvedTargetPrs: Record<string, number | "unread" | null> = {};
  for (const targetSha of parsed.targetShas) {
    resolvedTargetPrs[targetSha] = readSubjectPr(targetSha, ctx.repo, ctx.env);
  }
  const commit: RevertCommitInput = { sha: commitSha, message, resolvedTargetPrs };
  return scanCommitForReverts(commit, ctx.repo);
}

export function runRevertPass(
  ctx: RunContext,
  push: PushRangeResult,
  sighting: string,
  loadRecords: () => LoadedRecords,
): void {
  const noRevert = `no new commit among the ${push.pushed.length} pushed up to ${ctx.runSha.slice(0, 12)} names a pull request it reverts: no revert record`;
  const scans = push.pushed.map((commitSha) => scanSinglePushedCommit(ctx, commitSha));

  if (!scans.some((s) => s.prNumbers.length > 0 || s.unreadTargets.length > 0)) {
    ctx.write(noRevert);
    return;
  }
  const loaded = loadRecords();
  const detected = selectFreshReverts(scans, collectListedRevertCommits(loaded.records));
  for (const already of detected.alreadyListedCommits) {
    ctx.write(`${already.slice(0, 12)} is already listed on a revert record`);
  }
  if (detected.freshCommits.length === 0) {
    ctx.write(noRevert);
    return;
  }

  setOutputs({ "reverted-prs": detected.revertedPrs.join(" ") }, ctx.env.GITHUB_OUTPUT);
  const isLane = detected.unproven
    ? true
    : classifyMergeQueue(ctx, loadRecords, [], detected.revertedPrs);
  if (!isLane) {
    ctx.write(
      `no pull request ${ctx.runSha.slice(0, 12)}'s push reverts was put in the merge queue by the lanes App: no revert record`,
    );
    return;
  }

  const revertBlock = push.inCheckout
    ? runLiftTool("revert-block", detected.freshCommits, ctx.env)
    : "";
  const rendered = renderRevertRecord({
    runSha: ctx.runSha,
    repoUrl: ctx.repoUrl,
    sighting,
    revertedPrs: detected.revertedPrs,
    freshCommits: detected.freshCommits,
    unreadByCommit: detected.unreadByCommit,
    revertBlock,
  });
  setOutputs(
    {
      "revert-title": rendered.title,
      "revert-commits": detected.freshCommits.join(" "),
      "revert-filer": loaded.laneFiler,
      "revert-body": rendered.body,
    },
    ctx.env.GITHUB_OUTPUT,
  );
  ctx.write(
    `handed the revert demotion issue for ${ctx.runSha.slice(0, 12)} to the file-revert job`,
  );
}

export function updateExistingRecord(options: {
  readonly ctx: RunContext;
  readonly record: ExistingRecord;
  readonly laneFiler: string;
  readonly passed: boolean;
  readonly attempt: number;
  readonly canaryBlock: string;
}): number {
  const { ctx, record, laneFiler, passed, attempt, canaryBlock } = options;
  const rawComments = readIssueComments(ctx.repo, record.number, ctx.env);
  const filerCommentBodies = filterFilerComments(rawComments, laneFiler);
  const decision = decideExistingRecordAction({
    record,
    passed,
    runUrl: ctx.runUrl,
    attempt,
    filerCommentBodies,
    canaryBlock,
  });

  if (decision.postLiftComment && canaryBlock) {
    const liftRes = runGhCommand(
      [
        "api",
        "-X",
        "POST",
        `repos/${ctx.repo}/issues/${record.number}/comments`,
        "-f",
        `body=${renderCanaryLiftComment(canaryBlock)}`,
      ],
      { env: ctx.env },
    );
    if (liftRes.status === 0) {
      ctx.write(`recorded the deleted content on #${record.number}`);
    } else {
      ctx.write(`::warning::could not record the deleted content on #${record.number}`);
    }
  }

  if (decision.action === "no-op-unrelated-pass" || decision.action === "no-op-already-recorded") {
    ctx.write(decision.logMessage);
    return 0;
  }

  if (decision.action === "reopen-and-comment") {
    const reopenRes = runGhCommand(
      ["api", "-X", "PATCH", `repos/${ctx.repo}/issues/${record.number}`, "-f", "state=open"],
      { env: ctx.env },
    );
    if (reopenRes.status !== 0) return 1;
    ctx.write(`reopened #${record.number}`);
  }

  const commentRes = runGhCommand(
    [
      "api",
      "-X",
      "POST",
      `repos/${ctx.repo}/issues/${record.number}/comments`,
      "-f",
      `body=${decision.note ?? ""}`,
    ],
    { env: ctx.env },
  );
  if (commentRes.status !== 0) return 1;
  ctx.write(decision.logMessage);
  return 0;
}
