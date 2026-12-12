import { execFileSync } from "node:child_process";
import { appendFileSync, mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { setTimeout as delay } from "node:timers/promises";
import { pathToFileURL } from "node:url";

import {
  attribute,
  commitStatus,
  confirm,
  countRevertsToday,
  decide,
  failingChecks,
  firstParentRange,
  LOG_MARKER,
  MARKER_PATTERN,
  plannedRevert,
  renderReport,
  renderRevertCommitMessage,
  renderRevertPrBody,
  renderUnreportedNote,
  resolveRedMain,
  revertMarker,
} from "./red-main.mjs";
import { budgetedClient, pages } from "../lib/github-rest.mjs";
import { readRedMain } from "../lib/lane-config.mjs";
import { ACTIONS_BOT_ID as BOT_ID } from "../lib/lane-vocabulary.mjs";
import { KINDS, parseRecordMarker, recordPrefix } from "./demotion-record.mjs";
import { escalateRevertFailure } from "./revert.mjs";

const DAY_MS = 86_400_000;
const FULL_EVENTS = new Set(["schedule", "workflow_dispatch"]);
const BOT = "github-actions[bot]";

export const client = (env, { pace = () => delay(300) } = {}) => budgetedClient(env, { budget: Number(env.CALL_BUDGET ?? 200), pace });

async function attemptChecks(call, repo, runId, attempt) {
  const jobs = await pages(call, `/repos/${repo}/actions/runs/${runId}/attempts/${attempt}/jobs`, { key: "jobs" });
  const annotations = {};
  for (const job of jobs.filter((j) => j.conclusion === "failure")) {
    annotations[job.id] = (await call("GET", `/repos/${repo}/check-runs/${job.id}/annotations?per_page=100`)) ?? [];
  }
  return failingChecks(jobs, annotations);
}

async function attempts(call, repo, run) {
  const first = await call("GET", `/repos/${repo}/actions/runs/${run.id}/attempts/1`);
  const result = {
    first: { attempt: 1, conclusion: first?.conclusion, checks: await attemptChecks(call, repo, run.id, 1) },
    latest: null,
  };
  if (run.run_attempt >= 2 && run.status === "completed") {
    result.latest = {
      attempt: run.run_attempt,
      conclusion: run.conclusion,
      checks: await attemptChecks(call, repo, run.id, run.run_attempt),
    };
  }
  return result;
}

async function awaitRerun(call, repo, runId, minutes, sleep) {
  let run = await call("GET", `/repos/${repo}/actions/runs/${runId}`);
  for (let waited = 0; waited < minutes && !(run.run_attempt >= 2 && run.status === "completed"); waited += 1) {
    await sleep(60_000);
    run = await call("GET", `/repos/${repo}/actions/runs/${runId}`);
  }
  return run;
}

async function enqueuer(call, repo, number) {
  const events = await pages(call, `/repos/${repo}/issues/${number}/timeline`, { max: 10 });
  return events.filter((e) => e.event === "added_to_merge_queue").at(-1)?.actor?.login ?? "";
}

const firstLine = (body) => (body ?? "").trimStart().split("\n")[0].trimEnd();

export function revertAppliesWithGit(basePath) {
  return (sha) => {
    try {
      execFileSync("git", ["-C", basePath, "merge-tree", "--write-tree", `--merge-base=${sha}`, "HEAD", `${sha}^`], {
        stdio: "ignore",
      });
      return true;
    } catch (error) {
      return error.status === 1 ? false : null;
    }
  };
}

async function fullRuns(call, repo, env) {
  const listed = await call(
    "GET",
    `/repos/${repo}/actions/workflows/${env.RUN_WORKFLOW_ID}/runs?branch=main&status=completed&created=%3C${env.RUN_CREATED}&per_page=100`,
  );
  return (listed?.workflow_runs ?? []).filter(
    (r) => r.head_branch === "main" && FULL_EVENTS.has(r.event) && r.created_at < env.RUN_CREATED,
  );
}

const newest = (runs) => [...runs].sort((a, b) => b.created_at.localeCompare(a.created_at))[0];

const lastGreen = (runs, sha) => newest(runs.filter((r) => r.conclusion === "success" && r.head_sha !== sha));

async function botIssues(call, repo) {
  return (await pages(call, `/repos/${repo}/issues?state=all&creator=${encodeURIComponent(BOT)}`)).filter(
    (i) => !i.pull_request && i.user?.id === BOT_ID,
  );
}

const logIssue = (issues) => issues.filter((i) => firstLine(i.body) === LOG_MARKER).sort((a, b) => a.number - b.number)[0];

async function logMarkers(call, repo, log) {
  if (!log) return [];
  const comments = await pages(call, `/repos/${repo}/issues/${log.number}/comments`);
  return comments
    .filter((c) => c.user?.id === BOT_ID)
    .map((c) => ({ match: MARKER_PATTERN.exec(firstLine(c.body)), at: c.created_at }))
    .filter((m) => m.match);
}

const unreportedReds = (runs, green, runId, markers) =>
  green
    ? runs
        .filter(
          (r) =>
            r.conclusion === "failure" &&
            String(r.id) !== String(runId) &&
            r.created_at > green.created_at &&
            !markers.some((m) => m.match[1] === String(r.id)),
        )
        .sort((a, b) => a.created_at.localeCompare(b.created_at))
        .map((r) => ({ url: r.html_url, sha: r.head_sha }))
    : [];

async function noteUnreported(call, repo, { log, run, unreported, summary }) {
  if (unreported.length === 0) return { posted: false, summary };
  if (!log) {
    return { posted: false, summary: `${summary} No log issue yet, so no note names these unreported reds: ${unreported.map((r) => r.url).join(", ")}.` };
  }
  await call("POST", `/repos/${repo}/issues/${log.number}/comments`, { body: renderUnreportedNote({ run, unreported }) });
  return { posted: false, summary: `${summary} Noted ${unreported.length} unreported red ${unreported.length === 1 ? "run" : "runs"} on #${log.number}.` };
}

export async function report(env, { call, sleep, clock, loadConfig, revertApplies, executeRevert = null }) {
  const repo = env.REPOSITORY;
  if (!/^[0-9a-f]{40}$/.test(env.RUN_SHA ?? "") || !/^[1-9][0-9]*$/.test(env.RUN_ID ?? "") || !Number.isFinite(Date.parse(env.RUN_CREATED))) {
    throw new Error("RUN_SHA, RUN_ID and RUN_CREATED must be a full commit SHA, a run id and a time");
  }
  const { redMain, agentIdentity } = loadConfig();
  const config = resolveRedMain(redMain);
  const runUrl = env.RUN_URL;

  const run = await awaitRerun(call, repo, env.RUN_ID, config["confirm-wait-minutes"], sleep);
  const evidence = await attempts(call, repo, run);
  const verdict = confirm(evidence.first, evidence.latest);
  const now = clock();
  const runInfo = { id: run.id, attempt: run.run_attempt, sha: env.RUN_SHA, url: runUrl };
  if (!verdict.confirmed) {
    const summary = `Red main not confirmed for ${runUrl}: ${verdict.reason}. Nothing to attribute.`;
    const candidates = await fullRuns(call, repo, env);
    const greenBefore = lastGreen(candidates, env.RUN_SHA);
    if (unreportedReds(candidates, greenBefore, run.id, []).length === 0) return { posted: false, summary };
    const log = logIssue(await botIssues(call, repo));
    const unreported = unreportedReds(candidates, greenBefore, run.id, await logMarkers(call, repo, log));
    return noteUnreported(call, repo, { log, run: runInfo, unreported, summary });
  }

  const runs = await fullRuns(call, repo, env);
  const green = lastGreen(runs, env.RUN_SHA);
  const base = green ? { sha: green.head_sha, url: green.html_url } : null;
  let range = null;
  let commits = [];
  if (base) {
    const compare = await call("GET", `/repos/${repo}/compare/${base.sha}...${env.RUN_SHA}`);
    commits = (compare?.commits ?? []).map((c) => ({
      sha: c.sha,
      parent: c.parents?.[0]?.sha,
      message: c.commit?.message ?? "",
      committedAt: c.commit?.committer?.date ?? "",
    }));
    range = firstParentRange(base.sha, env.RUN_SHA, commits, 25);
  }

  const statuses = { [env.RUN_SHA]: "red" };
  const rows = [];
  for (const sha of range ?? []) {
    const commit = commits.find((c) => c.sha === sha);
    const number = Number(/\(#(\d+)\)$/.exec(firstLine(commit.message))?.[1]) || null;
    const own = newest(runs.filter((r) => r.head_sha === sha));
    if (sha !== env.RUN_SHA) {
      statuses[sha] = commitStatus(own && { conclusion: own.conclusion, ...(await attempts(call, repo, own)) }, verdict.checks);
    }
    rows.push({
      sha,
      number,
      enqueuer: number ? await enqueuer(call, repo, number) : "",
      status: statuses[sha],
      evidence: sha === env.RUN_SHA ? `${runUrl}/attempts/${run.run_attempt}` : own && `${own.html_url} (${own.conclusion})`,
    });
  }

  const issues = await botIssues(call, repo);
  const log = logIssue(issues);
  const record = issues.find((i) => KINDS.some((kind) => firstLine(i.body).startsWith(recordPrefix(kind, env.RUN_SHA))))?.number;
  const canary = issues.find((i) => {
    const marker = parseRecordMarker(firstLine(i.body));
    return marker?.signal === "canary" && i.state === "open" && (range ?? []).includes(marker.sha);
  });

  const markers = await logMarkers(call, repo, log);
  const unreported = unreportedReds(runs, green, run.id, markers);
  if (markers.some((m) => m.match[1] === String(run.id) && m.match[2] === String(run.run_attempt))) {
    const summary = `#${log.number} already reports ${runUrl}/attempts/${run.run_attempt}.`;
    return noteUnreported(call, repo, { log, run: runInfo, unreported, summary });
  }

  const attribution = range ? attribute(base.sha, range, statuses) : null;
  let culprit = null;
  let decision = null;
  let revert = null;
  if (attribution?.culprit) {
    const row = rows.find((r) => r.sha === attribution.culprit);
    const commit = commits.find((c) => c.sha === attribution.culprit);
    const pull = row.number ? await call("GET", `/repos/${repo}/pulls/${row.number}`) : null;
    culprit = {
      sha: row.sha,
      number: row.number,
      enqueuer: row.enqueuer,
      message: commit.message,
      labels: (pull?.labels ?? []).map((l) => l.name),
      mergedAt: pull?.merged_at ?? commit.committedAt,
    };
    const reverts = (await call("GET", `/repos/${repo}/issues?state=all&labels=auto-revert&sort=created&direction=desc&per_page=100`)) ?? [];
    const ownReverts = reverts.filter(
      (i) => i.pull_request && (i.user?.login ?? "").toLowerCase() === agentIdentity.toLowerCase(),
    );
    const since = Date.parse(now) - DAY_MS;
    const decided = markers.filter((m) => m.match[4] === "auto-revert");
    const culpritTag = revertMarker(culprit.sha);
    decision = decide({
      culprit,
      agentIdentity,
      config,
      now,
      revertsToday: countRevertsToday({ ownReverts, decided, since }),
      culpritDecided:
        decided.some((m) => m.match[3] === culprit.sha) ||
        reverts.some((i) => i.pull_request && (i.body ?? "").includes(culpritTag)),
      platformFault: canary ? `canary record #${canary.number} is open on a merge in the range` : null,
      revertApplies: revertApplies(culprit.sha),
    });
    revert = config.remedy === "rollback" ? plannedRevert(culprit, decision.decision, runUrl) : null;
  }

  let target = log?.number;
  if (!target) {
    const created = await call("POST", `/repos/${repo}/issues`, {
      title: config["dry-run"] ? "Red-main revert decisions (dry-run log)" : "Red-main revert decisions",
      type: "Task",
      body: `${LOG_MARKER}\n\nOne comment per confirmed red full run on main: the culprit post-merge-file-demotion-issues.yml's report job pinned, the evidence runs, and the revert it opens (or would open in dry-run). A run that reports nothing notes any unreported reds here. docs/conventions/pr-pipeline/README.md, "Red main", states the rule.`,
    });
    target = created.number;
  }

  let revertPlan = null;
  let execution = null;
  if (!config["dry-run"] && decision?.decision === "auto-revert" && revert && culprit) {
    revertPlan = {
      shouldRevert: true,
      culpritSha: culprit.sha,
      culpritNumber: culprit.number ?? "",
      branch: revert.branch,
      title: revert.title,
      commitMessage: renderRevertCommitMessage({ culprit, runUrl, checks: verdict.checks }),
      prBody: renderRevertPrBody({ culprit, run: runInfo, verdict, record, log: target }),
      reinstateTitle: revert.reinstate,
      failingChecks: verdict.checks.join(", "),
      runAttempt: String(runInfo.attempt),
      verdictReason: verdict.reason,
      logNumber: target,
      recordNumber: record ?? "",
    };
    if (typeof executeRevert === "function") {
      try {
        execution = await executeRevert(revertPlan);
        if (execution?.status === "failed") {
          await escalateRevertFailure({
            call,
            repo,
            logNumber: target,
            culprit,
            revert,
            run: runInfo,
            stage: execution.stage || "revert",
            error: execution.error || "rollback failed",
          });
        }
      } catch (error) {
        const message = String(error?.message ?? error);
        execution = { status: "failed", stage: "revert", error: message };
        await escalateRevertFailure({
          call,
          repo,
          logNumber: target,
          culprit,
          revert,
          run: runInfo,
          stage: "revert",
          error: message,
        });
      }
    } else {
      execution = { status: "prepared" };
    }
  }

  const body = renderReport({
    run: runInfo,
    verdict,
    base,
    range: range && rows,
    attribution,
    culprit,
    decision,
    revert,
    config,
    record,
    unreported,
    execution,
  });
  await call("POST", `/repos/${repo}/issues/${target}/comments`, { body });
  return { posted: true, target, body, summary: body, revertPlan, execution };
}

export function writeReportOutputs(result, env = process.env) {
  const plan = result?.revertPlan;
  const shouldRevert = Boolean(plan?.shouldRevert && result?.execution?.status !== "failed");
  if (env.GITHUB_OUTPUT) {
    const pairs = {
      "should-revert": shouldRevert ? "true" : "false",
      "log-number": result?.target ?? "",
    };
    if (shouldRevert) {
      pairs["culprit-sha"] = plan.culpritSha;
      pairs["culprit-number"] = plan.culpritNumber;
      pairs["revert-branch"] = plan.branch;
      pairs["revert-title"] = plan.title;
      pairs["reinstate-title"] = plan.reinstateTitle;
      pairs["failing-checks"] = plan.failingChecks;
      pairs["run-attempt"] = plan.runAttempt;
      pairs["verdict-reason"] = plan.verdictReason;
      pairs["record-number"] = plan.recordNumber;
    }
    const lines = Object.entries(pairs)
      .map(([key, value]) => `${key}=${String(value ?? "").replace(/[\r\n]+/g, " ")}\n`)
      .join("");
    appendFileSync(env.GITHUB_OUTPUT, lines);
  }
  if (shouldRevert && env.REVERT_OUT_DIR) {
    mkdirSync(env.REVERT_OUT_DIR, { recursive: true });
    writeFileSync(join(env.REVERT_OUT_DIR, "revert-body.md"), `${plan.prBody}\n`);
    writeFileSync(join(env.REVERT_OUT_DIR, "revert-commit-message.txt"), `${plan.commitMessage}\n`);
  }
}

async function main(env = process.env) {
  const result = await report(env, {
    call: client(env),
    sleep: (ms) => delay(ms),
    clock: () => new Date().toISOString(),
    loadConfig: () => readRedMain(env.BASE_PATH || ".base"),
    revertApplies: revertAppliesWithGit(env.BASE_PATH),
  });
  writeReportOutputs(result, env);
  console.log(result.posted ? `reported on #${result.target}` : result.summary);
  if (env.GITHUB_STEP_SUMMARY) appendFileSync(env.GITHUB_STEP_SUMMARY, `${result.summary}\n`);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  main().catch((error) => {
    console.log(`::error::${error.message}`);
    process.exitCode = 1;
  });
}
