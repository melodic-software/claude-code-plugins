import { markUndelivered, sendToIntake } from "./github-records.ts";
import {
  fetchBaselineRun,
  fetchComparePage,
  fetchGreenRuns,
  fetchNewerGreen,
  readConfirmWaitMinutes,
  readFailingChecks,
  runSuiteJudge,
} from "./github-runs.ts";
import { runGhCommand } from "./issue-publisher.ts";
import {
  attributeCommitRange,
  type CompareCommit,
  evaluateBaseSha,
  MAX_RANGE_COMMITS,
  noRangeMessage,
  type RangeCommitEntry,
  selectGreenBaseRun,
} from "./range-attribution.ts";
import { evaluateRerunPoll, resolveConfirmWaitPolls } from "./run-gate.ts";

export interface RunContext {
  readonly repo: string;
  readonly repoUrl: string;
  readonly eventName: string;
  readonly runEvent: string;
  readonly runSha: string;
  readonly runUrl: string;
  readonly runId: string;
  readonly runWorkflowId: string;
  readonly runCreated: string;
  readonly runTriggeringActor: string;
  readonly runCommitMessage: string;
  readonly env: NodeJS.ProcessEnv;
  readonly write: (line: string) => void;
}

export interface JudgePhaseResult {
  readonly stop: boolean;
  readonly attempt: number;
  readonly nowChecks: readonly string[];
  readonly quarantineHandoffFailed: boolean;
}

export interface ResolvedRange {
  readonly base: string;
  readonly range: readonly RangeCommitEntry[];
  readonly noRange: string;
}

function escapeAnnotation(value: string): string {
  return value.replaceAll("%", "%25").replaceAll("\r", "%0D").replaceAll("\n", "%0A");
}

function sleepSeconds(seconds: number): Promise<void> {
  if (seconds <= 0) return Promise.resolve();
  return new Promise((resolve) => setTimeout(resolve, seconds * 1000));
}

function checkDispatchRecovery(ctx: RunContext, attempt: number): boolean {
  if (ctx.eventName !== "workflow_dispatch") return false;
  const newer = fetchNewerGreen({
    repo: ctx.repo,
    workflowId: ctx.runWorkflowId,
    runId: ctx.runId,
    runCreated: ctx.runCreated,
    runSha: ctx.runSha,
    env: ctx.env,
  });
  if (!newer) return false;
  ctx.write(
    `::notice::${ctx.runUrl} is red at attempt ${attempt}, but main already recovered: run ${newer.id} at ${newer.sha.slice(0, 12)} passed on main after it, so nothing filed`,
  );
  return true;
}

function readLatestPollState(ctx: RunContext): {
  readonly attempt: number | null;
  readonly status: string;
  readonly conclusion: string;
} | null {
  const res = runGhCommand(["api", `repos/${ctx.repo}/actions/runs/${ctx.runId}`], {
    env: ctx.env,
  });
  if (res.status !== 0) return null;
  try {
    const latest = JSON.parse(res.stdout) as {
      run_attempt?: unknown;
      status?: unknown;
      conclusion?: unknown;
    };
    return {
      attempt: typeof latest.run_attempt === "number" ? latest.run_attempt : null,
      status: typeof latest.status === "string" ? latest.status : "",
      conclusion: typeof latest.conclusion === "string" ? latest.conclusion : "",
    };
  } catch {
    return null;
  }
}

function triggerFailedJobsRerun(ctx: RunContext): void {
  const rerunRes = runGhCommand(
    ["api", "-X", "POST", `repos/${ctx.repo}/actions/runs/${ctx.runId}/rerun-failed-jobs`],
    { env: ctx.env },
  );
  if (rerunRes.status !== 0) {
    ctx.write(`::warning::could not re-run ${ctx.runUrl}; waiting for any re-run already started`);
  }
}

async function waitForConfirmRerun(
  ctx: RunContext,
  initialAttempt: number,
): Promise<{ readonly stop: boolean; readonly attempt: number }> {
  let attempt = initialAttempt;
  const policy = resolveConfirmWaitPolls(
    attempt,
    ctx.runTriggeringActor,
    ctx.eventName,
    readConfirmWaitMinutes(".base"),
  );
  if (!policy.shouldPoll) {
    return { stop: checkDispatchRecovery(ctx, attempt), attempt };
  }
  if (policy.triggerRerun) {
    triggerFailedJobsRerun(ctx);
  }
  const parsedPoll = Number(ctx.env.POLL_SECONDS ?? "60");
  const pollSeconds = Number.isFinite(parsedPoll) ? parsedPoll : 60;
  for (let i = 0; i < policy.polls; i += 1) {
    await sleepSeconds(pollSeconds);
    const state = readLatestPollState(ctx);
    if (!state) continue;
    const decision = evaluateRerunPoll(state.attempt, state.status, state.conclusion);
    if (decision.action === "passed") {
      ctx.write(decision.message);
      return { stop: true, attempt };
    }
    if (decision.action === "failed-rerun") {
      attempt = decision.attempt;
      break;
    }
    if (checkDispatchRecovery(ctx, attempt)) {
      return { stop: true, attempt };
    }
  }
  if (attempt === 1) {
    ctx.write(
      `::warning::the re-run of ${ctx.runUrl} did not finish within ${policy.polls} minutes: judging attempt 1`,
    );
  }
  return { stop: checkDispatchRecovery(ctx, attempt), attempt };
}

function diffAgainstBaseline(
  ctx: RunContext,
  initialNow: readonly string[],
): { readonly nowChecks: string[]; readonly keptChecks: string[]; readonly baseId: string } {
  const baseline = fetchBaselineRun({
    repo: ctx.repo,
    workflowId: ctx.runWorkflowId,
    runEvent: ctx.runEvent,
    runCreated: ctx.runCreated,
    runSha: ctx.runSha,
    env: ctx.env,
  });
  if (baseline === null) {
    return { nowChecks: [...initialNow], keptChecks: [], baseId: "" };
  }
  const beforeSet = new Set<string>(
    baseline.conclusion === "success"
      ? []
      : readFailingChecks(baseline.id, baseline.attempt, true, ctx.env),
  );
  return {
    nowChecks: initialNow.filter((c) => !beforeSet.has(c)),
    keptChecks: initialNow.filter((c) => beforeSet.has(c)),
    baseId: baseline.id,
  };
}

function handoffQuarantineIssues(ctx: RunContext, issues: readonly number[]): boolean {
  let failed = false;
  for (const q of issues) {
    const intake = sendToIntake(ctx.repo, q, ctx.env, ctx.write);
    if (!intake.ok) {
      ctx.write(
        `::error::quarantine issue #${q} was not sent to intake triage: the next alert run retries it`,
      );
      markUndelivered({
        repo: ctx.repo,
        issueNumber: q,
        payload: `issue=${q}`,
        env: ctx.env,
        write: ctx.write,
      });
      failed = true;
    }
  }
  return failed;
}

export async function confirmAndJudgeRun(
  ctx: RunContext,
  initialAttempt: number,
): Promise<JudgePhaseResult> {
  const confirmed = await waitForConfirmRerun(ctx, initialAttempt);
  const attempt = confirmed.attempt;
  if (confirmed.stop) {
    return { stop: true, attempt, nowChecks: [], quarantineHandoffFailed: false };
  }

  const rawNow = readFailingChecks(ctx.runId, attempt, false, ctx.env);
  if (rawNow.length === 0) {
    ctx.write(
      `::warning::${ctx.runUrl} failed only on checks no merge can cause (the all-branches gitleaks scan): not a demotion`,
    );
    return { stop: true, attempt, nowChecks: [], quarantineHandoffFailed: false };
  }

  const diffed = diffAgainstBaseline(ctx, rawNow);
  let nowChecks = diffed.nowChecks;
  const judged = runSuiteJudge({
    repo: ctx.repo,
    runId: ctx.runId,
    attempt,
    nowChecks,
    keptChecks: diffed.keptChecks,
    env: ctx.env,
  });
  ctx.write(judged.rawOutput);
  const quarantineHandoffFailed = handoffQuarantineIssues(ctx, judged.quarantineIssues);

  if (judged.exitCode >= 2 && judged.exitCode <= 4) {
    const errText = escapeAnnotation(judged.error || "no error in its output");
    ctx.write(
      `::warning::the suite judge exited ${judged.exitCode}, so every newly failing check demotes: ${errText}`,
    );
  }
  if (judged.exitCode === 0 && nowChecks.length > 0) {
    ctx.write(
      `::notice::${ctx.runUrl} failed only in suites outside the merges' affected set or quarantined: not a demotion`,
    );
    return { stop: true, attempt, nowChecks: [], quarantineHandoffFailed };
  }

  const newlyRedCount = nowChecks.length;
  if (judged.exitCode === 1 && judged.demoting.length > 0) {
    nowChecks = [...judged.demoting];
  }
  if (nowChecks.length === 0) {
    ctx.write(
      `::warning::${ctx.runUrl} failed only on checks already failing before ${ctx.runSha.slice(0, 12)} (run ${diffed.baseId}): not a demotion`,
    );
    return { stop: true, attempt, nowChecks: [], quarantineHandoffFailed };
  }
  if (newlyRedCount === 0) {
    ctx.write(
      `::warning::${ctx.runUrl} failed on checks already failing before ${ctx.runSha.slice(0, 12)}, whose suites' quarantine expired: a demotion`,
    );
  }
  return { stop: false, attempt, nowChecks, quarantineHandoffFailed };
}

export function resolveCommitRange(ctx: RunContext): ResolvedRange {
  const greenRuns = fetchGreenRuns(ctx.repo, ctx.runWorkflowId, ctx.runCreated, ctx.env);
  if (greenRuns === null) {
    ctx.write(
      `::warning::could not read main's green full runs before ${ctx.runUrl}: its range is unknown`,
    );
    return { base: "", range: [], noRange: noRangeMessage("base-read-failed") };
  }
  const candidateBase = selectGreenBaseRun(greenRuns, ctx.runCreated);
  const baseCheck = evaluateBaseSha(candidateBase, ctx.runSha);
  if (baseCheck !== null) {
    return { base: baseCheck.base ?? "", range: [], noRange: baseCheck.message };
  }
  const base = candidateBase ?? "";
  const commits: CompareCommit[] = [];
  let page = 1;
  let pages = 1;
  let total = 0;

  while (page <= pages) {
    const got = fetchComparePage({
      repo: ctx.repo,
      base,
      headSha: ctx.runSha,
      page,
      env: ctx.env,
    });
    if (got === null) {
      ctx.write(
        `::warning::could not list page ${page} of the commits from ${base} to ${ctx.runSha}: the range is unknown`,
      );
      return { base, range: [], noRange: noRangeMessage("compare-read-failed", { base }) };
    }
    if (page === 1) {
      total = got.totalCommits;
      pages = Math.floor((total + 99) / 100);
      if (total > MAX_RANGE_COMMITS) {
        return {
          base,
          range: [],
          noRange: noRangeMessage("too-many-commits", { base, totalCommits: total }),
        };
      }
    }
    commits.push(...got.commits);
    page += 1;
  }

  const attributed = attributeCommitRange({
    base,
    headSha: ctx.runSha,
    totalCommits: total,
    commits,
  });
  if (attributed.ok) {
    return { base, range: attributed.range, noRange: "" };
  }
  return { base, range: [], noRange: attributed.message };
}
