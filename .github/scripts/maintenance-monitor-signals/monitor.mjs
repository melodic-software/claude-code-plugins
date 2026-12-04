import { execFileSync } from "node:child_process";
import { appendFileSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import process from "node:process";
import { setTimeout as delay } from "node:timers/promises";
import { fileURLToPath, pathToFileURL } from "node:url";

import { createGitHub } from "../lib/github-client.mjs";
import { FIELD_API, statusWriter } from "../../actions/resolve-config/write-status.mjs";
import { collect, JOBS_ARTIFACT, JOBS_FILE, jobsCarryFile, listFiled, parseEpisodeCarry, parseHeldCarry, parseJobsCarry } from "./collect.mjs";
import { FILING, fenced, incidentRules, partlyReadSignals, planIssues, readMarker, renderBody, renderRetire, unreadSignals } from "./issues.mjs";
import { detect, holdRule } from "./signals.mjs";
import { budgetedClient } from "../lib/github-rest.mjs";
import { graphqlCall } from "../lib/run-jobs.mjs";
import { ghDownloadArtifact, newestTrustedArtifact } from "../pr-merge/rotation.mjs";

const WORKFLOW_PATH = ".github/workflows/maintenance-monitor-signals.yml";
const CONFIG = fileURLToPath(new URL("../../../docs/conventions/pr-pipeline.yaml", import.meta.url));

export async function readJobsCarry({ env, repo, actions, download, now = new Date() }) {
  const carry = { jobs: new Map(), held: null, episodes: {} };
  if (!env.JOBS_CARRY_PATH) return carry;
  const warn = (what, error) => console.log(`::warning::monitoring lane: ${what}: ${error?.message ?? error}`);
  let text;
  try {
    const found = await newestTrustedArtifact({ repo, runId: String(env.GITHUB_RUN_ID), actions, name: JOBS_ARTIFACT, workflow: WORKFLOW_PATH });
    if (found === undefined) return carry;
    if (found.artifactId === undefined) throw new Error(`run ${found.runId}'s ${JOBS_ARTIFACT} artifact has no id`);
    download ??= ghDownloadArtifact({ repo, token: env.GITHUB_TOKEN, dir: env.RUNNER_TEMP ?? tmpdir(), name: JOBS_ARTIFACT, file: JOBS_FILE });
    text = download(found.artifactId);
  } catch (error) {
    warn("nothing carried, so every run's jobs are read", error);
    return carry;
  }
  const parts = [
    ["jobs", () => parseJobsCarry(text, repo), "no job reads carried, so every run's jobs are read"],
    ["held", () => parseHeldCarry(text, repo), "no held runs carried"],
    ["episodes", () => parseEpisodeCarry(text, repo, now), "no signal timers carried, so each restarts"],
  ];
  for (const [field, parse, what] of parts) {
    try {
      carry[field] = parse();
    } catch (error) {
      warn(what, error);
    }
  }
  return carry;
}

function readMonitorLeaf({ path, run, query, parse, what }) {
  try {
    return parse(JSON.parse(run("yq", ["-o=json", query, path], { encoding: "utf8" })));
  } catch (error) {
    return new Error(`${what} not read: ${error?.message ?? error}`);
  }
}

export const readHoldRule = ({ path = CONFIG, run = execFileSync } = {}) =>
  readMonitorLeaf({ path, run, query: '.monitor."lane-holds" // {}', parse: holdRule, what: "the monitor.lane-holds rule was" });

export const readIncidentRules = ({ path = CONFIG, run = execFileSync } = {}) =>
  readMonitorLeaf({ path, run, query: ".monitor.incidents // {}", parse: incidentRules, what: "the monitor.incidents thresholds were" });

const WORK_STATUS_FIELD = 48484079;
const PRIORITY_FIELD = 49622037;
const INCIDENT_TYPE = "Bug";

export const incidentFields = (signal) => [
  { field_id: WORK_STATUS_FIELD, value: "needs-triage" },
  { field_id: PRIORITY_FIELD, value: FILING[signal].priority },
];

const nothingDone = () => ({ filed: [], updated: [], closed: [], retired: [], failed: [] });

export async function writePlan({ plan, call, repo, runUrl, leaveAgentReady = async () => {}, setFields = async () => {}, wait = () => delay(1000) }) {
  const done = nothingDone();
  for (const { family } of plan.file) {
    try {
      await wait();
      const issue = await call("POST", `/repos/${repo}/issues`, { title: FILING[family.signal].title, type: INCIDENT_TYPE, body: renderBody(family, runUrl) });
      done.filed.push(issue.number);
      if (issue.type?.name !== INCIDENT_TYPE) console.log(`::warning::#${issue.number} came back without Issue Type ${INCIDENT_TYPE}`);
      await wait();
      await setFields(issue.number, incidentFields(family.signal)).catch((error) => console.log(`::warning::#${issue.number}'s field values were not set: ${error.message}`));
    } catch (error) {
      done.failed.push({ target: family.signal, error: error.message });
    }
  }
  const attempt = async (number, into, write) => {
    try {
      await write();
      into.push(number);
    } catch (error) {
      done.failed.push({ target: `#${number}`, error: error.message });
    }
  };
  for (const { number, family } of plan.update) {
    await attempt(number, done.updated, async () => {
      await wait();
      await leaveAgentReady(number, "needs-triage", { orUnset: true });
      await wait();
      await call("PATCH", `/repos/${repo}/issues/${number}`, { body: renderBody(family, runUrl) });
    });
  }
  for (const { number, family } of plan.close) {
    await attempt(number, done.closed, async () => {
      await wait();
      await call("PATCH", `/repos/${repo}/issues/${number}`, { state: "closed", state_reason: "completed", body: renderBody(family, runUrl) });
    });
  }
  for (const { number } of plan.retire) {
    await attempt(number, done.retired, async () => {
      await wait();
      await call("POST", `/repos/${repo}/issues/${number}/comments`, { body: renderRetire(runUrl) });
      await wait();
      await call("PATCH", `/repos/${repo}/issues/${number}`, { state: "closed", state_reason: "not_planned" });
    });
  }
  return done;
}

export const statusLines = (plan) =>
  plan.status.flatMap(({ signal, state, findings }) => [
    `- **${signal}**: ${state}`,
    ...findings.flatMap((f) => ["", `\`${f.key}\` (${f.area}):`, "", fenced([f.summary, ...f.facts])]),
    ...(findings.length > 0 ? [""] : []),
  ]);

export const STATE_ARTIFACT = "monitor-signals-state";
export const stateLines = (plan) => plan.status.filter((s) => s.on).map(({ signal, state }) => JSON.stringify({ signal, state }));
export const writeStateLines = (path, plan, log = console.log) => {
  try {
    writeFileSync(path, stateLines(plan).map((line) => `${line}\n`).join(""));
  } catch (error) {
    log(`::warning::monitoring lane: the signal state lines were not written: ${error.message}`);
  }
};
export const loggedLines = (plan) => plan.logged.map((f) => `- logged, not filed: ${f.title} (${f.summary})`);

const ERROR_SIGNALS = new Set(["11 post-merge unreadable"]);
export const errorLines = (findings) => findings.filter((f) => ERROR_SIGNALS.has(f.signal)).map((f) => `::error::${f.title}: ${f.summary}`);

async function main(env = process.env) {
  const repo = env.REPOSITORY;
  const replay = Boolean(env.NOW);
  const now = replay ? new Date(env.NOW) : new Date();
  const windowStart = new Date(now.getTime() - Number(env.WINDOW_MINUTES ?? 65) * 60_000);
  const call = budgetedClient(env, { budget: Number(env.CALL_BUDGET ?? 250) });
  const get = (path) => call("GET", path);
  const graphql = graphqlCall(call);
  const getStatus = async (url) => {
    const response = await fetch(url, { signal: AbortSignal.timeout(20_000) });
    if (!response.ok) throw new Error(`${url}: HTTP ${response.status}`);
    return response.json();
  };
  const readArtifact = async (id, files = null) => {
    const dir = mkdtempSync(join(env.RUNNER_TEMP ?? tmpdir(), "monitor-"));
    const unzip = (...name) => execFileSync("unzip", ["-p", join(dir, "a.zip"), ...name], { encoding: "utf8", maxBuffer: 16 << 20 });
    try {
      writeFileSync(join(dir, "a.zip"), await get(`/repos/${repo}/actions/artifacts/${id}/zip`));
      return files ? Object.fromEntries(files.map((name) => [name, unzip(name)])) : JSON.parse(unzip());
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  };
  // GET /rate_limit does not count against the rate limit: https://docs.github.com/en/rest/rate-limit/rate-limit
  const ownRate = replay ? null : ((await get("/rate_limit").catch(() => null))?.resources?.core ?? null);
  const carry = await readJobsCarry({ env, repo, actions: call, now });

  const data = await collect({
    carriedJobs: carry.jobs,
    holds: { rule: readHoldRule(), carried: carry.held },
    get,
    graphql,
    getStatus,
    readArtifact,
    repo,
    now,
    windowStart,
    agentIdentity: env.AGENT_IDENTITY,
    ownRate: ownRate && { used: ownRate.used, limit: ownRate.limit, remaining: ownRate.remaining },
  });
  const findings = detect(data);
  const rules = readIncidentRules();
  const gaps = [...data.gaps];
  if (rules instanceof Error) gaps.push(`incident thresholds: ${rules.message}`);
  const existing = (await listFiled({ get, repo })).filter((i) => readMarker(i.body));
  const plan = planIssues({ findings, existing, unread: unreadSignals(gaps), partly: partlyReadSignals(gaps), rules: rules instanceof Error ? {} : rules, episodes: carry.episodes, now });
  if (env.JOBS_CARRY_PATH) {
    try {
      writeFileSync(env.JOBS_CARRY_PATH, jobsCarryFile(repo, data.jobsCarry, data.heldCarry, { at: now.toISOString(), signals: plan.episodes }));
    } catch (error) {
      console.log(`::warning::monitoring lane: the job reads and signal timers were not carried: ${error.message}`);
    }
  }
  if (env.STATE_LINES_PATH) writeStateLines(env.STATE_LINES_PATH, plan);
  const runUrl = `${env.GITHUB_SERVER_URL ?? "https://github.com"}/${repo}/actions/runs/${env.GITHUB_RUN_ID ?? 0}`;

  let done = nothingDone();
  if (!env.DRY_RUN) {
    const github = createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL || undefined });
    const { leaveAgentReady } = await statusWriter({ env, github, repository: repo });
    const setFields = (number, values) => github("POST", `/repos/${repo}/issues/${number}/issue-field-values`, { issue_field_values: values }, FIELD_API);
    done = await writePlan({ plan, call, repo, runUrl, leaveAgentReady, setFields });
  }

  const list = (numbers) => numbers.map((n) => `#${n}`).join(", ") || "none";
  const lines = [
    `### Monitoring lane${env.DRY_RUN ? " (dry run)" : ""}`,
    "",
    `Window ${windowStart.toISOString()} to ${now.toISOString()}. Findings: ${findings.length}. Filed: ${list(done.filed)}. Updated: ${list(done.updated)}. Closed: ${list(done.closed)}. Rolling issues retired: ${list(done.retired)}. Calls: ${call.used()}.`,
    "",
    ...statusLines(plan),
    ...loggedLines(plan),
    ...plan.file.map((p) => `- plan: file ${p.family.signal}`),
    ...plan.update.map((p) => `- plan: update #${p.number} ${p.family.signal}`),
    ...plan.close.map((p) => `- plan: clear and close #${p.number} ${p.family.signal}`),
    ...plan.retire.map((p) => `- plan: retire #${p.number} \`${p.key}\``),
    ...plan.skip.map((s) => `- plan: skip ${s.family} (${s.reason}${s.number ? `, #${s.number}` : ""})`),
    ...gaps.map((g) => `- not read: ${g}`),
    ...done.failed.map((f) => `- failed ${f.target}: ${f.error}`),
  ];
  if (env.GITHUB_STEP_SUMMARY) appendFileSync(env.GITHUB_STEP_SUMMARY, `${lines.join("\n")}\n`);
  else console.log(lines.join("\n"));
  for (const gap of gaps) console.log(`::warning::monitoring lane: not read: ${gap}`);
  for (const line of errorLines(findings)) console.log(line);
  if (done.failed.length > 0) {
    console.log(`::error::${done.failed.length} monitoring lane write(s) failed; see the step summary`);
    process.exitCode = 1;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  await main();
}
