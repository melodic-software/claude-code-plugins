import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import process from "node:process";

import { isMainModule } from "../../scripts/lib/step-runtime.mjs";
import { confirmAndJudgeRun, type RunContext, resolveCommitRange } from "./confirm-and-judge.ts";
import {
  type PushRangeResult,
  readSubjectPr,
  resolvePushRange,
  runLiftTool,
} from "./git-push-reader.ts";
import { reconcileFixIssues } from "./github-records.ts";
import { fetchCancelledJobCount } from "./github-runs.ts";
import { createIssue, setIssueFields } from "./issue-publisher.ts";
import type { RangeCommitEntry } from "./range-attribution.ts";
import { findMatchingRecord, recordHasLiftBlock, selectFixChecks } from "./record-matcher.ts";
import {
  classifyMergeQueue,
  createRecordLoader,
  runRevertPass,
  updateExistingRecord,
} from "./record-reconciler.ts";
import { type CanaryRemoverEntry, renderDemotionRecord } from "./record-renderer.ts";
import {
  type DemotionSignal,
  evaluateRunGate,
  POSITIVE_INT_PATTERN,
  SHA40_PATTERN,
  shouldSkipCancelledRun,
} from "./run-gate.ts";

function collectCanaryLiftAndRemovers(
  ctx: RunContext,
  push: PushRangeResult,
): { readonly canaryBlock: string; readonly removers: readonly CanaryRemoverEntry[] } {
  if (!push.wholePush) {
    return { canaryBlock: "", removers: [] };
  }
  const sinkDir = mkdtempSync(path.join(tmpdir(), "demotion-removed-"));
  try {
    const sinkFile = path.join(sinkDir, "removed-by.txt");
    const canaryBlock = runLiftTool("canary-block", push.pushed, ctx.env, sinkFile);
    const removedSet = new Set<string>();
    try {
      for (const line of readFileSync(sinkFile, "utf8").split("\n")) {
        const sha = line.trim();
        if (SHA40_PATTERN.test(sha)) removedSet.add(sha);
      }
    } catch {
      removedSet.clear();
    }
    const removers: CanaryRemoverEntry[] = [];
    for (let i = push.pushed.length - 1; i >= 0; i -= 1) {
      const sha = push.pushed[i];
      if (sha && removedSet.has(sha)) {
        removers.push({ sha, prNumber: readSubjectPr(sha, ctx.repo, ctx.env) });
      }
    }
    return { canaryBlock, removers };
  } finally {
    rmSync(sinkDir, { recursive: true, force: true });
  }
}

function buildRunContext(env: NodeJS.ProcessEnv, write: (line: string) => void): RunContext {
  const repo = env.GITHUB_REPOSITORY ?? "";
  return {
    repo,
    repoUrl: `${env.GITHUB_SERVER_URL || "https://github.com"}/${repo}`,
    eventName: env.EVENT_NAME ?? "",
    runEvent: env.RUN_EVENT ?? "",
    runSha: env.RUN_SHA ?? "",
    runUrl: env.RUN_URL ?? "",
    runId: env.RUN_ID ?? "",
    runWorkflowId: env.RUN_WORKFLOW_ID ?? "",
    runCreated: env.RUN_CREATED ?? "",
    runTriggeringActor: env.RUN_TRIGGERING_ACTOR ?? "",
    runCommitMessage: env.RUN_COMMIT_MESSAGE ?? "",
    env,
    write,
  };
}

function applyRecordFields(
  ctx: RunContext,
  recordNumber: string,
  signal: DemotionSignal,
  fixOver: boolean,
): boolean {
  if (signal === "canary" || fixOver) {
    const ok = setIssueFields({
      repo: ctx.repo,
      issueNumber: recordNumber,
      fields: { workStatus: "needs-triage", priority: "critical" },
      env: ctx.env,
    });
    if (!ok) {
      ctx.write(`::error::record '${recordNumber}' was filed without Work status needs-triage`);
      return false;
    }
    return true;
  }
  const ok = setIssueFields({
    repo: ctx.repo,
    issueNumber: recordNumber,
    fields: {
      workStatus: "needs-triage",
      priority: "critical",
      size: "small",
      risk: "low",
      uncertainty: "known",
    },
    env: ctx.env,
  });
  if (!ok) {
    ctx.write(`::warning::could not set the field values of record '${recordNumber}'`);
  }
  return true;
}

interface FileNewRecordInput {
  readonly ctx: RunContext;
  readonly signal: DemotionSignal;
  readonly attempt: number;
  readonly base: string;
  readonly range: readonly RangeCommitEntry[];
  readonly noRange: string;
  readonly newly: boolean;
  readonly nowChecks: readonly string[];
  readonly removers: readonly CanaryRemoverEntry[];
  readonly canaryBlock: string;
  readonly cachedPush: PushRangeResult | null;
  readonly loadRecords: ReturnType<typeof createRecordLoader>;
}

function fileNewRecordAndFixes(input: FileNewRecordInput): number {
  const { ctx, signal, attempt, base, range, noRange } = input;
  const lane = classifyMergeQueue(ctx, input.loadRecords, range);
  const fixSelection = input.newly
    ? selectFixChecks(input.nowChecks)
    : { newlyNamed: [], fixChecks: [], fixOver: false };
  const rendered = renderDemotionRecord({
    signal,
    lane,
    runSha: ctx.runSha,
    repoUrl: ctx.repoUrl,
    sighting: `${ctx.runUrl}/attempts/${attempt}`,
    commitMessage: ctx.runCommitMessage,
    base,
    range,
    noRange,
    removers: input.removers,
    pushedCount: input.cachedPush?.pushed.length ?? 0,
    wholePush: input.cachedPush?.wholePush ?? false,
    canaryBlock: input.canaryBlock,
    newlyNamed: fixSelection.newlyNamed,
    fixOver: fixSelection.fixOver,
  });

  const created = createIssue({
    repo: ctx.repo,
    type: "Bug",
    title: rendered.title,
    body: rendered.body,
    env: ctx.env,
  });
  if (!created.ok) return 1;
  if (created.returnedType !== "Bug") {
    process.stderr.write(`::warning::#${created.number} came back without Issue Type Bug\n`);
  }
  if (!applyRecordFields(ctx, created.number, signal, fixSelection.fixOver)) {
    return 1;
  }
  ctx.write(`filed the ${signal} ${rendered.kindLabel} for ${ctx.runSha}`);

  if (fixSelection.fixChecks.length === 0) return 0;
  if (!POSITIVE_INT_PATTERN.test(created.number) || !POSITIVE_INT_PATTERN.test(ctx.runId)) {
    ctx.write(
      `::error::record number '${created.number}' or run id '${ctx.runId}' is not a number: no fix issue filed`,
    );
    return 1;
  }

  const onRecord = `${rendered.recordKind} record #${created.number}`;
  const runLink = `${ctx.repoUrl}/actions/runs/${ctx.runId}/attempts/${attempt}`;
  const merges =
    range.length > 0
      ? `\`${base.slice(0, 12)}..${ctx.runSha.slice(0, 12)}\`, listed on ${onRecord}`
      : `unknown, see ${onRecord}`;
  const loaded = input.loadRecords();
  const allDelivered = reconcileFixIssues({
    repo: ctx.repo,
    recordNumber: created.number,
    runSha: ctx.runSha,
    signal,
    onRecord,
    merges,
    runLink,
    fixChecks: fixSelection.fixChecks,
    ownRecords: loaded.ownRecords,
    env: ctx.env,
    write: ctx.write,
  });
  return allDelivered ? 0 : 1;
}

interface ReconcileRecordInput {
  readonly ctx: RunContext;
  readonly signal: DemotionSignal;
  readonly passed: boolean;
  readonly attempt: number;
  readonly resolvedRange: {
    readonly base: string;
    readonly range: readonly RangeCommitEntry[];
    readonly noRange: string;
  };
  readonly newly: boolean;
  readonly nowChecks: readonly string[];
  readonly getPushRange: () => PushRangeResult;
  readonly getCachedPushRange: () => PushRangeResult | null;
  readonly loadRecords: ReturnType<typeof createRecordLoader>;
}

function reconcileOrFileRecord(input: ReconcileRecordInput): number {
  const { ctx, signal, passed, attempt } = input;
  const loaded = input.loadRecords();
  const matched = findMatchingRecord(loaded.records, {
    sha: ctx.runSha,
    signal,
    runUrl: ctx.runUrl,
  });
  const hasBlock = matched !== null && recordHasLiftBlock(loaded.records, matched.number);
  const lift =
    signal === "canary" && !passed && !hasBlock
      ? collectCanaryLiftAndRemovers(ctx, input.getPushRange())
      : { canaryBlock: "", removers: [] as readonly CanaryRemoverEntry[] };

  if (passed && matched === null) {
    ctx.write(`attempt ${attempt} passed and no record exists: nothing to file`);
    return 0;
  }
  if (matched !== null) {
    return updateExistingRecord({
      ctx,
      record: matched,
      laneFiler: loaded.laneFiler,
      passed,
      attempt,
      canaryBlock: lift.canaryBlock,
    });
  }
  return fileNewRecordAndFixes({
    ctx,
    signal,
    attempt,
    base: input.resolvedRange.base,
    range: input.resolvedRange.range,
    noRange: input.resolvedRange.noRange,
    newly: input.newly,
    nowChecks: input.nowChecks,
    removers: lift.removers,
    canaryBlock: lift.canaryBlock,
    cachedPush: input.getCachedPushRange(),
    loadRecords: input.loadRecords,
  });
}

function createPushRangeCache(ctx: RunContext): {
  readonly get: () => PushRangeResult;
  readonly peek: () => PushRangeResult | null;
} {
  let cache: PushRangeResult | null = null;
  return {
    peek: () => cache,
    get: () => {
      cache ??= resolvePushRange({
        repo: ctx.repo,
        workflowId: ctx.runWorkflowId,
        runCreated: ctx.runCreated,
        runSha: ctx.runSha,
        env: ctx.env,
        write: ctx.write,
      });
      return cache;
    },
  };
}

function isZeroJobCancelledRun(
  ctx: RunContext,
  checkCancelledZeroJobs: boolean,
  attempt: number,
  runWorkflow: string,
): boolean {
  if (!checkCancelledZeroJobs) return false;
  const skip = shouldSkipCancelledRun(
    fetchCancelledJobCount(ctx.repo, ctx.runId, attempt, ctx.env),
    runWorkflow,
  );
  if (skip.skip && skip.message) {
    ctx.write(skip.message);
    return true;
  }
  return false;
}

export async function runDemotionFiler(env: NodeJS.ProcessEnv = process.env): Promise<number> {
  let handoffFailed = env.RETRY_OUTCOME === "failure";
  const write = (line: string): void => {
    process.stdout.write(`${line}\n`);
  };
  const finish = (code: number): number => (code === 0 ? (handoffFailed ? 1 : 0) : code);

  const ctx = buildRunContext(env, write);
  const runWorkflow = env.RUN_WORKFLOW ?? "";
  const runConclusion = env.RUN_CONCLUSION ?? "";
  const gate = evaluateRunGate({
    workflow: runWorkflow,
    event: ctx.runEvent,
    conclusion: runConclusion,
    attempt: env.RUN_ATTEMPT ?? "",
    branch: env.RUN_BRANCH ?? "",
    repo: env.RUN_REPO ?? "",
    targetRepo: ctx.repo,
    sha: ctx.runSha,
    eventName: ctx.eventName,
  });
  if (gate.outcome !== "proceed") {
    write(gate.message);
    return finish(gate.exitCode);
  }
  if (isZeroJobCancelledRun(ctx, gate.checkCancelledZeroJobs, gate.attempt, runWorkflow)) {
    return finish(0);
  }

  let attempt = gate.attempt;
  let newly = false;
  let nowChecks: readonly string[] = [];
  if (!gate.passed && gate.signal !== "canary") {
    const judged = await confirmAndJudgeRun(ctx, attempt);
    attempt = judged.attempt;
    handoffFailed = handoffFailed || judged.quarantineHandoffFailed;
    if (judged.stop) return finish(0);
    nowChecks = judged.nowChecks;
    newly = true;
  }

  const resolvedRange =
    gate.signal === "canary" ? { base: "", range: [], noRange: "" } : resolveCommitRange(ctx);
  const loadRecords = createRecordLoader(ctx);
  const pushCache = createPushRangeCache(ctx);

  if (gate.signal === "canary") {
    runRevertPass(ctx, pushCache.get(), `${ctx.runUrl}/attempts/${attempt}`, loadRecords);
  }
  if (gate.quiet) {
    write(
      `${runWorkflow} concluded ${runConclusion} on attempt ${attempt}: no canary record to file`,
    );
    return finish(0);
  }

  return finish(
    reconcileOrFileRecord({
      ctx,
      signal: gate.signal,
      passed: gate.passed,
      attempt,
      resolvedRange,
      newly,
      nowChecks,
      getPushRange: pushCache.get,
      getCachedPushRange: pushCache.peek,
      loadRecords,
    }),
  );
}

if (isMainModule(import.meta.url)) {
  runDemotionFiler(process.env)
    .then((code) => {
      process.exitCode = code;
    })
    .catch((error) => {
      process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`);
      process.exitCode = 1;
    });
}
