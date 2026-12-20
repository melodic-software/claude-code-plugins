import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";
import { gunzipSync } from "node:zlib";

import { readRecord } from "../../.github/scripts/lib/lane-outcome.mjs";
import { LANE_WORKFLOWS, REPO, UsageError } from "./pull.mjs";
import { query, readRows } from "./store.mjs";

const DAY = 24 * 60 * 60 * 1000;
const PER_PAGE = 100;
const MAX_PLAIN = 256 * 1024 * 1024;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const NAME = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,99}$/;
const LEG_SUFFIX = /(?:-(?:subscription|fallback|key|rung-up|chunks|spec|[acd]?\d+))+$/;
/** The 7 days a lane-transcript artifact is kept, so both columns cover one window by default. */
export const DEFAULT_DAYS = 7;
export const RUNS_READ = 5;
/** Most runs of a gated lane stop before the model runs, so up to this many runs are tried per run read. */
export const TRIES_PER_RUN = 5;
/** The run count the runs API reports at most for a filtered listing. */
export const COUNT_CAP = 2500;
export const CALL_BUDGET = 600;
export const UNNAMED = "(unnamed)";
const USAGE = `usage: lifecycle-columns.mjs work [--repo OWNER/REPO] [--since YYYY-MM-DD] [--until YYYY-MM-DD] [--runs N] [--budget N]
       lifecycle-columns.mjs skills --sink DIR [--since YYYY-MM-DD] [--until YYYY-MM-DD]`;
const FLAGS = { work: ["repo", "since", "until", "runs", "budget"], skills: ["sink", "since", "until"] };

class BudgetSpent extends Error {}
class FetchFailed extends Error {}
class RateLimited extends Error {}

function parseFlagPairs(command, rest) {
  const flags = {};
  for (let i = 0; i < rest.length; i += 2) {
    const name = /^--([a-z]+)$/.exec(rest[i])?.[1];
    if (!FLAGS[command].includes(name) || rest[i + 1] === undefined || name in flags) throw new UsageError(USAGE);
    flags[name] = rest[i + 1];
  }
  return flags;
}

export function parseArgs(argv, now = Date.now()) {
  const [command, ...rest] = argv;
  if (!(command in FLAGS)) throw new UsageError(USAGE);
  const flags = parseFlagPairs(command, rest);
  const day = (ms) => new Date(ms).toISOString().slice(0, 10);
  flags.until ??= day(now);
  flags.since ??= day(Date.parse(flags.until) - (DEFAULT_DAYS - 1) * DAY);
  if (!DATE.test(flags.since) || !DATE.test(flags.until) || flags.since > flags.until) throw new UsageError(USAGE);
  for (const name of ["runs", "budget"]) {
    if (!(name in flags)) continue;
    if (!/^[1-9]\d*$/.test(flags[name])) throw new UsageError(USAGE);
    flags[name] = Number(flags[name]);
  }
  if (command === "skills" && !(flags.sink && path.isAbsolute(flags.sink))) throw new UsageError("skills needs --sink with an absolute directory path");
  return { command, flags };
}

const median = (values) => {
  const sorted = values.filter((v) => typeof v === "number" && Number.isFinite(v)).sort((a, b) => a - b);
  if (sorted.length === 0) return null;
  const mid = sorted.length >> 1;
  return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
};
const round = (value, places = 0) => (value === null ? null : Math.round(value * 10 ** places) / 10 ** places);
const sum = (values) => (values.some((v) => typeof v === "number") ? values.reduce((total, v) => total + (typeof v === "number" ? v : 0), 0) : null);
const callsOf = (record) => sum(Object.values(record.githubCalls ?? {}).flatMap((c) => [c.requests, c.graphql]));
/** githubCalls is the job's count so far, so records that share a spanId (one job's chunks) count it once. */
const callsOnce = (records) => {
  const spans = new Set();
  return sum(records.map((r) => (r.spanId && spans.has(r.spanId) ? null : (spans.add(r.spanId), callsOf(r)))));
};
const tokensOf = (record) => (record.usage ? sum(Object.values(record.usage)) : null);
const runMinutes = (run) => (Date.parse(run.updated_at) - Date.parse(run.run_started_at ?? run.created_at)) / 60000;
const kilo = (n) => (n >= 1000 ? `${round(n / 1000)}k` : String(n));

export function workCell(task) {
  if (task.runs_in_window === 0) return "no runs in window";
  const timing = `${task.runs_in_window >= COUNT_CAP ? `${COUNT_CAP}+` : task.runs_in_window} runs, median ${task.run_minutes} min per run`;
  if (!task.runs_read) return `${timing}; ${task.lane ? "no lane-outcome record in the runs read (rerun `work` with a larger `--runs`)" : "no lane-outcome record (Actions runs API)"}`;
  const m = task.median;
  const parts = [m.turns !== null && `${m.turns} turns`, m.duration_min !== null && `${m.duration_min} min in the model`, m.tokens !== null && `${kilo(m.tokens)} tokens`, m.github_calls !== null && `${m.github_calls} GitHub calls`].filter(Boolean);
  return `${timing}; per run, median of ${task.runs_read} read: ${parts.join(", ")}${task.models.length ? `; ${task.models.join(", ")}` : ""}`;
}

function createGhClient(deps, budget) {
  const meter = { calls: 0, budget, exhausted: false, failed: 0, failures: [] };
  const api = (url) => {
    if (meter.calls >= meter.budget) throw new BudgetSpent();
    meter.calls++;
    try {
      return JSON.parse(deps.gh(["api", url]).toString("utf8"));
    } catch (error) {
      if (/rate limit|HTTP 429/i.test(String(error?.stderr ?? error?.message))) throw new RateLimited();
      meter.failed++;
      meter.failures.push(`${url.replace(/\?.*$/, "")}: ${error?.status === undefined ? (error?.name ?? "error") : `gh exited ${error.status}`}`);
      throw new FetchFailed();
    }
  };
  const orNull = (call) => {
    try {
      return call();
    } catch (error) {
      if (error instanceof FetchFailed) return null;
      throw error;
    }
  };
  const pages = (url, key) => {
    const items = [];
    for (let page = 1; ; page++) {
      const body = api(`${url}${url.includes("?") ? "&" : "?"}per_page=${PER_PAGE}&page=${page}`);
      const got = (key ? body?.[key] : body) ?? [];
      items.push(...got);
      if (got.length < PER_PAGE) break;
    }
    return items;
  };
  return { meter, api, orNull, pages };
}

function appendRunAnnotations(ofRun, runId, annotations) {
  for (const { message } of annotations) {
    const record = readRecord(message);
    if (!record || (record.runId ?? runId) !== runId) continue;
    const activity = record.activity ?? null;
    if (!ofRun.has(activity)) ofRun.set(activity, []);
    ofRun.get(activity).push(record);
  }
}

function collectRunRecords(repo, run, client) {
  const checkRuns = client.orNull(() => client.pages(`repos/${repo}/check-suites/${run.check_suite_id}/check-runs`, "check_runs"));
  const ofRun = new Map();
  for (const checkRun of (checkRuns ?? []).filter((c) => c.output?.annotations_count > 0)) {
    const annotations = client.orNull(() => client.pages(`repos/${repo}/check-runs/${checkRun.id}/annotations`, null)) ?? [];
    appendRunAnnotations(ofRun, run.id, annotations);
  }
  return ofRun;
}

function mergeRunRecords(perKey, ofRun) {
  for (const [activity, records] of ofRun) {
    if (!perKey.has(activity)) perKey.set(activity, []);
    perKey.get(activity).push(records);
  }
}

function collectLaneActivityRecords({ repo, runs, listPage, runsRead, client }) {
  const perKey = new Map();
  const maxTries = runsRead * TRIES_PER_RUN;
  let withRecords = 0;
  let tried = 0;
  for (let page = 1, batch = runs; batch.length > 0 && withRecords < runsRead && tried < maxTries; batch = listPage(++page)?.workflow_runs ?? []) {
    for (const run of batch.filter((r) => r.head_repository?.id === r.repository?.id)) {
      if (withRecords >= runsRead || tried >= maxTries) break;
      tried++;
      const ofRun = collectRunRecords(repo, run, client);
      if (ofRun.size > 0) withRecords++;
      mergeRunRecords(perKey, ofRun);
    }
    if (batch.length < PER_PAGE) break;
  }
  return perKey;
}

function buildActivityTask(base, workflow, activity, runRecords) {
  const each = (pick) => median(runRecords.map((records) => sum(records.map(pick))));
  const githubCalls = median(runRecords.map(callsOnce));
  const durationMs = each((r) => r.durationMs);
  return {
    ...base,
    key: activity ? `${workflow} ${activity}` : workflow,
    activity,
    runs_read: runRecords.length,
    median: {
      turns: round(each((r) => r.turns)),
      duration_min: round(durationMs === null ? null : durationMs / 60000, 1),
      cost_usd: round(each((r) => r.costUsd), 2),
      tokens: round(each(tokensOf)),
      github_calls: round(githubCalls),
    },
    models: [...new Set(runRecords.flat().flatMap((r) => r.models ?? []))].sort(),
  };
}

function summarizeWorkflow({ repo, workflow, since, until, runsRead, client }) {
  const listPage = (page) =>
    client.orNull(() => client.api(`repos/${repo}/actions/workflows/${workflow}/runs?status=completed&created=${since}..${until}&per_page=${PER_PAGE}&page=${page}`));
  const listing = listPage(1);
  if (!listing) return [];
  const runs = listing.workflow_runs ?? [];
  const base = {
    key: workflow,
    workflow,
    activity: null,
    lane: LANE_WORKFLOWS.includes(workflow),
    runs_in_window: listing.total_count ?? runs.length,
    run_minutes: round(median(runs.map(runMinutes)), 1),
    runs_read: 0,
  };
  if (!base.lane) return [base];
  const perKey = collectLaneActivityRecords({ repo, runs, listPage, runsRead, client });
  if (perKey.size === 0) return [base];
  return [...perKey]
    .sort(([a], [b]) => String(a).localeCompare(String(b)))
    .map(([activity, runRecords]) => buildActivityTask(base, workflow, activity, runRecords));
}

/**
 * Work per run for every workflow with runs in the window: the run count and
 * wall time from the Actions runs API, and for a workflow in LANE_WORKFLOWS the
 * lane-outcome records of its newest runs, read from check-run annotations and
 * summed per run and activity. A fork's run is skipped, as pull-outcomes skips it.
 */
export function work({ repo, since, until, runs: runsRead = RUNS_READ, budget = CALL_BUDGET, deps }) {
  const client = createGhClient(deps, budget);
  const { meter } = client;
  const tasks = [];
  try {
    const workflows = client.pages(`repos/${repo}/actions/workflows`, "workflows")
      .map((w) => String(w.path ?? ""))
      .filter((p) => /^\.github\/workflows\/[^/]+\.ya?ml$/.test(p))
      .map((p) => path.basename(p))
      .sort();
    for (const workflow of workflows) {
      tasks.push(...summarizeWorkflow({ repo, workflow, since, until, runsRead, client }));
    }
  } catch (error) {
    if (!(error instanceof BudgetSpent)) throw error;
    meter.exhausted = true;
  }
  return { window: { since, until }, gh_calls: meter.calls, budget_exhausted: meter.exhausted, fetch_failed: meter.failed, failures: meter.failures, tasks: tasks.map((t) => ({ ...t, cell: workCell(t) })) };
}

export const activityOf = (jobId) => String(jobId ?? "").replace(LEG_SUFFIX, "") || null;
const named = (value) => (typeof value === "string" && NAME.test(value) ? value : UNNAMED);
const bump = (counts, name) => (counts[name] = (counts[name] ?? 0) + 1);
const sorted = (counts) => Object.fromEntries(Object.entries(counts).sort(([a, x], [b, y]) => y - x || a.localeCompare(b)));
const listed = (counts) => Object.entries(counts).map(([name, n]) => `${name} ×${n}`).join(", ");

export function skillCell(task) {
  if (task.transcripts === 0) return task.pruned > 0 ? `no transcript left in the sink (${task.pruned} pruned)` : "no transcripts in window";
  const parts = [Object.keys(task.skills).length && `skills ${listed(task.skills)}`, Object.keys(task.subagents).length && `subagents ${listed(task.subagents)}`].filter(Boolean);
  return `${task.transcripts} transcript${task.transcripts === 1 ? "" : "s"}: ${parts.length ? parts.join("; ") : "no skill or subagent call"}`;
}

function readTranscriptMessages(file) {
  try {
    const parsed = JSON.parse(gunzipSync(readFileSync(file), { maxOutputLength: MAX_PLAIN }).toString("utf8"));
    return Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

function tallyContentToolUses(content, task) {
  for (const part of content) {
    if (part?.type !== "tool_use") continue;
    if (part.name === "Skill") bump(task.skills, named(part.input?.skill));
    else if (part.name === "Agent" || part.name === "Task") bump(task.subagents, named(part.input?.subagent_type ?? "general-purpose"));
  }
}

function tallyTranscriptToolUses(messages, task) {
  for (const message of messages) {
    if (message?.type !== "assistant" || !Array.isArray(message.message?.content)) continue;
    tallyContentToolUses(message.message.content, task);
  }
}

/**
 * Skill and subagent calls per lane and activity, counted from the transcripts
 * the puller already opened into the sink: each Skill tool call's skill and
 * each Agent or Task tool call's subagent type. Only names that pass NAME are
 * printed, so no transcript text reaches the output.
 */
export function skills({ sink, since, until }) {
  const byKey = new Map();
  for (const row of query(readRows(sink), { since, until })) {
    const activity = activityOf(row.job_id);
    const key = `${row.lane}.yml${activity ? ` ${activity}` : ""}`;
    if (!byKey.has(key)) byKey.set(key, { key, transcripts: 0, pruned: 0, unreadable: 0, skills: {}, subagents: {} });
    const task = byKey.get(key);
    if (!row.transcript) {
      task.pruned++;
      continue;
    }
    const messages = readTranscriptMessages(path.join(sink, row.transcript));
    if (!messages) {
      task.unreadable++;
      continue;
    }
    task.transcripts++;
    tallyTranscriptToolUses(messages, task);
  }
  const tasks = [...byKey.values()]
    .sort((a, b) => a.key.localeCompare(b.key))
    .map((t) => ({ ...t, skills: sorted(t.skills), subagents: sorted(t.subagents) }))
    .map((t) => ({ ...t, cell: skillCell(t) }));
  return { window: { since, until }, tasks };
}

const inCi = (env) => Boolean(env.CI || env.GITHUB_ACTIONS);

export const ghDeps = (env, exec = execFileSync) => ({ gh: (args) => exec(env.LANE_TRANSCRIPTS_GH || "gh", args, { env, maxBuffer: 64 * 1024 * 1024, stdio: ["ignore", "pipe", "pipe"] }) });

function runSkillsCommand(flags, env, io) {
  if (inCi(env)) {
    io.err("refused: skills reads opened lane transcripts and runs only in an attended local session, never in CI (CI or GITHUB_ACTIONS is set)\n");
    return 2;
  }
  try {
    io.out(`${JSON.stringify(skills({ sink: flags.sink, since: flags.since, until: flags.until }))}\n`);
    return 0;
  } catch (error) {
    io.err(`skills failed: ${error?.code ?? error?.name ?? "error"}\n`);
    return 1;
  }
}

function workFailureMessage(error) {
  if (error instanceof RateLimited) return "rate-limited: gh reported a rate limit";
  if (error instanceof FetchFailed) return "the workflow listing failed";
  return `${error?.name}: ${error?.message}`;
}

export function main(argv = process.argv.slice(2), env = process.env, deps = undefined, io = { out: (s) => process.stdout.write(s), err: (s) => process.stderr.write(s) }) {
  let parsed;
  try {
    parsed = parseArgs(argv);
  } catch (error) {
    io.err(`${error.message}\n`);
    return 2;
  }
  const { command, flags } = parsed;
  if (command === "skills") return runSkillsCommand(flags, env, io);
  const d = deps ?? ghDeps(env);
  try {
    const report = work({ repo: flags.repo ?? REPO, since: flags.since, until: flags.until, runs: flags.runs, budget: flags.budget, deps: d });
    io.out(`${JSON.stringify(report)}\n`);
    if (report.fetch_failed > 0) io.err(`${report.fetch_failed} gh call(s) failed and their runs are left out: ${report.failures.join("; ")}\n`);
    if (report.budget_exhausted) io.err(`stopped at the gh call budget of ${flags.budget ?? CALL_BUDGET}; the report covers the workflows read before it\n`);
    return 0;
  } catch (error) {
    io.err(`work failed: ${workFailureMessage(error)}\n`);
    return 1;
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) process.exitCode = main();
