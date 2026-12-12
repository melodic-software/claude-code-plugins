import { readFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { writeOutputs } from "../check-kill-switch/check-kill-switch.mjs";
import { commitPulls, createGitHub, GitHubError, graphQLReader, isFault } from "../../scripts/lib/github-client.mjs";
import { loadTrustedList, trustedListPath } from "../../scripts/lib/trusted-actors.mjs";
import { checkTrustedWorkflowRun } from "./trusted-workflow-run.mjs";

export { loadTrustedList };

const PR_NUMBER = /^[1-9][0-9]{0,9}$/;
const HEAD_REF = /^[A-Za-z0-9._/-]+$/;
const SHA = /^[0-9a-f]{40}$/;
const RUN_ID = /^[1-9][0-9]{0,19}$/;
const RUN_ATTEMPT = /^[1-9][0-9]{0,4}$/;
const ENV_ID = /^[1-9][0-9]{0,14}$/;
const ACTIONS_BOT_ID = 41898282; // magic-id: allow GitHub platform github-actions[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const DISPATCHER_EVENTS = new Set(["push", "schedule", "workflow_dispatch"]);
const RELAY_EVENT = "pull_request_review_comment";
const WINDOW_MS = 10 * 60 * 1000;
const DISPATCH_JOB = "Dispatch";
const RECORD_NAME = /^pr-unblock-dispatched(-[1-9][0-9]{0,14})+$/;
const RECORD_PREFIX = "pr-unblock-dispatched-";
const RUN_RECORD_NAME = /^pr-feedback-dispatched-([1-9][0-9]{0,14})-([1-9][0-9]{0,14})$/;
const TARGET_EVENT = "pull_request_target";
const TARGET_DISPATCHED = ".github/workflows/pr-refine.yml";
const TARGET_RECORD_NAME = /^pr-unblock-target-dispatched-([0-9a-f]{40})-([1-9][0-9]{0,14})$/;
const DISPATCH_CHAINS = {
  ".github/workflows/pr-verify.yml": { ".github/workflows/pr-dispatch-feedback.yml": ["workflow_run"] },
};
const CHAIN_EVENTS = new Set(["push", "schedule", "workflow_dispatch", "workflow_run"]);
const CHAIN_RECORD_NAME = /^chain-dispatched(-[1-9][0-9]{0,14})+$/;
const CHAIN_RECORD_PREFIX = "chain-dispatched-";
const CHAIN_RUN_RECORD_NAME = /^chain-run-dispatched-([0-9a-f]{40})-([1-9][0-9]{0,14})-([1-9][0-9]{0,14})$/;

function chainEvents(chains, dispatcherPath, dispatchedPath) {
  if (
    typeof dispatcherPath !== "string" ||
    typeof dispatchedPath !== "string" ||
    !Object.hasOwn(chains, dispatcherPath) ||
    !Object.hasOwn(chains[dispatcherPath], dispatchedPath)
  ) {
    return null;
  }
  return chains[dispatcherPath][dispatchedPath].filter((event) => CHAIN_EVENTS.has(event));
}

export const listedChainEvents = (dispatcherPath, dispatchedPath) =>
  Object.freeze(chainEvents(DISPATCH_CHAINS, dispatcherPath, dispatchedPath) ?? []);
const RECORD_WAIT_MS = 5000;
const RECORD_MAX_PAGES = 10;
const RECORD_MAX_CANDIDATES = 20;
const RECORD_MAX_SLEEPS = 24;
const RERUN_ATTEMPT = 2;
export const RECONCILER_ATTEMPT_CAP = 3;
const RECONCILER_EVENTS = new Set(["schedule", "workflow_dispatch"]);

export const rerunRecordName = (runId, attempt, headSha) => `reconcile-rerun-${runId}-${attempt}-${headSha}`;

export const ciStatusRerunRecordName = (runId, attempt, headSha) => `rerun-ci-status-${runId}-${attempt}-${headSha}`;

const reconcilerRecorder = (workflow) => ({
  workflow,
  attempts: (attempt) => attempt >= RERUN_ATTEMPT && attempt <= RECONCILER_ATTEMPT_CAP,
  name: rerunRecordName,
  started: (run, isListedHuman) => RECONCILER_EVENTS.has(run.event) && (run.event === "schedule" || isListedHuman(run.actor)),
  fromRecord: false,
});
const ciStatusRerunRecorder = (workflow) => ({
  workflow,
  attempts: (attempt) => attempt >= RERUN_ATTEMPT,
  name: ciStatusRerunRecordName,
  started: (run) => run.event === "workflow_run",
  fromRecord: true,
});

const defaultSleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export const loadTrustedActors = (listPath) => loadTrustedList(listPath).ids;

export function parseDeniedIds(value = "") {
  const tokens = value.split(/[\s,]+/).filter(Boolean);
  if (!tokens.every((token) => /^[1-9][0-9]{0,15}$/.test(token))) {
    throw new Error("denied actor ids must be positive integers");
  }
  return new Set(tokens.map(Number));
}

export const isListed = (ids, user) => Number.isInteger(user?.id) && ids.has(user.id);

const listedHuman = (list, deniedIds) => (user) => isListed(list.humans, user) && !deniedIds.has(user.id);

class Stop extends Error {
  constructor(reason, fault = false) {
    super(reason);
    this.reason = reason;
    this.fault = fault;
  }
}

export const FAULT_REASON = "read-fault";

export const REPOSITORY = /^[A-Za-z0-9-]+\/(?!\.\.?$)[A-Za-z0-9_.-]+$/;
const HEAD_READ_DELAYS_MS = [5000, 10_000, 20_000, 25_000];

async function headRefSha(github, pull) {
  const repository = pull.head?.repo?.full_name ?? "";
  const ref = pull.head?.ref;
  if (!REPOSITORY.test(repository) || typeof ref !== "string" || ref === "") {
    return null;
  }
  const encoded = ref.split("/").map(encodeURIComponent).join("/");
  try {
    const sha = (await github("GET", `/repos/${repository}/git/ref/heads/${encoded}`))?.object?.sha;
    return SHA.test(sha ?? "") ? sha : null;
  } catch (error) {
    if (error?.status === 404) {
      return null;
    }
    throw error;
  }
}

export async function readPull(github, base, prNumber, sleep, confirmable = () => true) {
  for (let read = 0; ; read += 1) {
    const pull = await github("GET", `${base}/pulls/${prNumber}`);
    if (!confirmable(pull)) {
      return { pull, headConfirmed: false };
    }
    const refSha = await headRefSha(github, pull);
    if (refSha !== null && refSha === pull.head?.sha) {
      return { pull, headConfirmed: true };
    }
    if (read === HEAD_READ_DELAYS_MS.length) {
      return { pull, headConfirmed: false };
    }
    await sleep(HEAD_READ_DELAYS_MS[read]);
  }
}

async function fetchPull(github, repository, number, sleep) {
  const sameRepo = (pull) => pull.head?.repo?.full_name === repository;
  let read;
  try {
    read = await readPull(github, `/repos/${repository}`, number, sleep, sameRepo);
  } catch (error) {
    throw new Stop("no-pr", isFault(error));
  }
  if (!read.headConfirmed && sameRepo(read.pull)) {
    throw new Stop("head-lag");
  }
  return read.pull;
}

async function resolveRunPull(github, repository, run, attemptTimeoutMs) {
  if (!SHA.test(run.head_sha ?? "")) {
    throw new Stop("no-pr");
  }
  let pulls;
  try {
    pulls = await commitPulls({
      repository,
      sha: run.head_sha,
      readRest: () => github("GET", `/repos/${repository}/commits/${run.head_sha}/pulls?per_page=100&page=1`),
      readGraphQL: graphQLReader(github),
      timeoutMs: attemptTimeoutMs,
    });
  } catch (error) {
    throw new Stop("no-pr", isFault(error));
  }
  const matches = pulls.filter(
    (pull) =>
      pull.state === "open" &&
      pull.head?.sha === run.head_sha &&
      pull.head?.repo?.full_name === repository,
  );
  if (matches.length !== 1) {
    throw new Stop("no-pr");
  }
  return matches[0];
}

const timeOf = (value) => (typeof value === "string" ? Date.parse(value) : Number.NaN);

async function readOrRefuse(github, apiPath, reason = "untrusted-actor") {
  let body;
  try {
    body = await github("GET", apiPath);
  } catch (error) {
    throw new Stop(reason, isFault(error));
  }
  if (!isPlainObject(body)) {
    throw new Stop(reason);
  }
  return body;
}

export async function readRerunner(github, repository, runId, runAttempt) {
  const refuse = "untrusted-rerunner";
  if (!RUN_ID.test(runId) || !RUN_ATTEMPT.test(runAttempt)) {
    throw new Stop(refuse);
  }
  const own = await readOrRefuse(github, `/repos/${repository}/actions/runs/${runId}`, refuse);
  if (String(own.id) !== runId || own.run_attempt !== Number(runAttempt) || !Number.isInteger(own.triggering_actor?.id)) {
    throw new Stop(refuse);
  }
  return own.triggering_actor.id;
}

async function checkRerunner({ github, repository, runId, runAttempt, pool, deniedIds }) {
  const rerunnerId = await readRerunner(github, repository, runId, runAttempt);
  if (!pool.has(rerunnerId) || deniedIds.has(rerunnerId)) {
    throw new Stop("untrusted-rerunner");
  }
}

export async function readDefaultBranchTip(github, repository, defaultBranch, reason) {
  let tagAbsent = false;
  let fault = false;
  try {
    await github("GET", `/repos/${repository}/git/ref/tags/${defaultBranch}`);
  } catch (error) {
    tagAbsent = error instanceof GitHubError && error.status === 404;
    fault = isFault(error);
  }
  if (!tagAbsent) {
    throw new Stop(reason, fault);
  }
  const tip = await readOrRefuse(github, `/repos/${repository}/git/ref/heads/${defaultBranch}`, reason);
  if (tip.ref !== `refs/heads/${defaultBranch}` || !SHA.test(tip.object?.sha ?? "")) {
    throw new Stop(reason);
  }
  return tip.object.sha;
}

export async function requireBehindTip(github, repository, headSha, tipSha, reason) {
  const comparison = await readOrRefuse(github, `/repos/${repository}/compare/${headSha}...${tipSha}`, reason);
  if (comparison.status !== "ahead" && comparison.status !== "identical") {
    throw new Stop(reason);
  }
}

async function requireOnDefaultBranch(github, repository, defaultBranch, headSha, reason) {
  const tip = await readDefaultBranchTip(github, repository, defaultBranch, reason);
  await requireBehindTip(github, repository, headSha, tip, reason);
}

function readRecordName(name, runId, kind) {
  if (typeof name !== "string") {
    return null;
  }
  if (kind === "chain-run") {
    const match = CHAIN_RUN_RECORD_NAME.exec(name);
    return match !== null && match[3] === runId ? { sha: match[1], upstream: match[2] } : null;
  }
  if (kind === "run" || kind === "target") {
    const match = (kind === "run" ? RUN_RECORD_NAME : TARGET_RECORD_NAME).exec(name);
    return match !== null && match[2] === runId ? match[1] : null;
  }
  const [pattern, prefix] = kind === "chain" ? [CHAIN_RECORD_NAME, CHAIN_RECORD_PREFIX] : [RECORD_NAME, RECORD_PREFIX];
  return pattern.test(name) && name.slice(prefix.length).split("-").includes(runId)
    ? true
    : null;
}

async function findRecord(github, runPath, dispatcherRunId, runId, kind) {
  const body = await readOrRefuse(github, `${runPath}/artifacts?per_page=100`);
  if (!Array.isArray(body.artifacts)) {
    throw new Stop("untrusted-actor");
  }
  for (const artifact of body.artifacts) {
    if (
      isPlainObject(artifact) &&
      artifact.expired === false &&
      Number.isSafeInteger(artifact.workflow_run?.id) &&
      String(artifact.workflow_run.id) === dispatcherRunId
    ) {
      const found = readRecordName(artifact.name, runId, kind);
      if (found !== null) {
        return found;
      }
    }
  }
  return null;
}

async function requireRecorded({ github, repository, dispatcherRunId, runId, kind, sleep }) {
  const runPath = `/repos/${repository}/actions/runs/${dispatcherRunId}`;
  for (let sleeps = 0; ; sleeps += 1) {
    const { status } = await readOrRefuse(github, runPath);
    const found = await findRecord(github, runPath, dispatcherRunId, runId, kind);
    if (found !== null) {
      return found;
    }
    if (sleeps === RECORD_MAX_SLEEPS) {
      throw new Stop("untrusted-actor");
    }
    console.log(
      `check-trusted-trigger: dispatcher record: absent, re-read ${sleeps + 1} (dispatcher run ${dispatcherRunId}, run ${runId})`,
    );
    await sleep(RECORD_WAIT_MS);
    if (status === "completed") {
      const late = await findRecord(github, runPath, dispatcherRunId, runId, kind);
      if (late !== null) {
        return late;
      }
      throw new Stop("untrusted-actor");
    }
  }
}

async function verifyDispatcher({
  github,
  repository,
  event,
  list,
  deniedIds,
  pull,
  dispatcherRunId,
  dispatcherWorkflow,
  runDispatcherWorkflow,
  runDispatcherUpstreams,
  runDispatcherRelay = "",
  expectedUpstreamHead,
  pushedCommit,
  lanesAppId,
  dispatchedWorkflow,
  reconcilerWorkflow = "",
  ciStatusRerunWorkflow = "",
  runId,
  chains,
  sleep,
}) {
  const defaultBranch = event.repository?.default_branch;
  if (
    !RUN_ID.test(dispatcherRunId) ||
    !RUN_ID.test(runId) ||
    dispatchedWorkflow === "" ||
    typeof defaultBranch !== "string" ||
    !HEAD_REF.test(defaultBranch) ||
    event.ref !== `refs/heads/${defaultBranch}`
  ) {
    throw new Stop("untrusted-actor");
  }
  const isListedHuman = listedHuman(list, deniedIds);
  const dispatcher = await readOrRefuse(github, `/repos/${repository}/actions/runs/${dispatcherRunId}`);
  const own = await readOrRefuse(github, `/repos/${repository}/actions/runs/${runId}`);
  const allowedEvents = chainEvents(chains, dispatcher.path, own.path);
  if (allowedEvents !== null) {
    await verifyChain({
      github,
      repository,
      defaultBranch,
      isListedHuman,
      lanesAppId,
      pull,
      dispatcher,
      own,
      allowedEvents,
      dispatcherRunId,
      runId,
      dispatchedWorkflow,
      runDispatcherUpstreams,
      expectedUpstreamHead,
      pushedCommit,
      event,
      list,
      deniedIds,
      reconcilerWorkflow,
      ciStatusRerunWorkflow,
      sleep,
    });
    return own;
  }
  const created = timeOf(own.created_at);
  const started = timeOf(dispatcher.run_started_at);
  const attempt = dispatcher.run_attempt;
  const viaRun = dispatcher.event === "workflow_run";
  const viaTarget = dispatcher.event === TARGET_EVENT;
  const windowStart = viaRun ? await dispatchJobStart(github, repository, dispatcherRunId, attempt) : started;
  const expectedPath = viaRun ? runDispatcherWorkflow : dispatcherWorkflow;
  const vouches = (user) =>
    Number.isInteger(user?.id) && (user.id === lanesAppId || isListedHuman(user));
  const repositoryId = event.repository?.id;
  const onThisPull = () =>
    Number.isInteger(repositoryId) &&
    typeof dispatcher.head_branch === "string" &&
    Array.isArray(dispatcher.pull_requests) &&
    dispatcher.pull_requests.some(
      (entry) =>
        entry?.number === pull.number &&
        entry.base?.ref === defaultBranch &&
        entry.base?.repo?.id === repositoryId &&
        entry.head?.repo?.id === repositoryId &&
        entry.head?.ref === dispatcher.head_branch,
    );
  const trusted =
    own.path === dispatchedWorkflow &&
    own.event === "workflow_dispatch" &&
    dispatcher.repository?.full_name === repository &&
    expectedPath !== "" &&
    dispatcher.path === expectedPath &&
    (viaTarget
      ? own.path === TARGET_DISPATCHED &&
        dispatcher.head_repository?.full_name === repository &&
        onThisPull() &&
        vouches(dispatcher.actor) &&
        vouches(dispatcher.triggering_actor)
      : dispatcher.head_branch === defaultBranch) &&
    (viaRun ||
      viaTarget ||
      (DISPATCHER_EVENTS.has(dispatcher.event) &&
        (dispatcher.event !== "workflow_dispatch" || isListedHuman(dispatcher.actor)))) &&
    SHA.test(dispatcher.head_sha ?? "") &&
    Number.isInteger(attempt) &&
    attempt >= 1 &&
    (attempt === 1 || isListedHuman(dispatcher.triggering_actor)) &&
    started <= created &&
    created <= Math.min(timeOf(dispatcher.updated_at), windowStart + WINDOW_MS);
  if (!trusted) {
    throw new Stop("untrusted-actor");
  }
  if (!viaTarget) {
    await requireOnDefaultBranch(github, repository, defaultBranch, dispatcher.head_sha, "untrusted-actor");
  }
  if (
    (expectedUpstreamHead !== "" && (!viaRun || !SHA.test(expectedUpstreamHead))) ||
    (pushedCommit !== "" && (expectedUpstreamHead === "" || !SHA.test(pushedCommit)))
  ) {
    throw new Stop("untrusted-actor");
  }
  const kind = viaRun ? "run" : viaTarget ? "target" : "push";
  const found = await requireRecorded({ github, repository, dispatcherRunId, runId, kind, sleep });
  if (viaTarget) {
    await requireOnDefaultBranch(github, repository, defaultBranch, found, "untrusted-actor");
  }
  if (viaRun) {
    const upstream = await readOrRefuse(github, `/repos/${repository}/actions/runs/${found}`);
    const relayed = runDispatcherRelay !== "" && upstream.path === runDispatcherRelay;
    const reconciler = reconcilerRecorder(reconcilerWorkflow);
    const recordedRerun =
      !relayed &&
      reconcilerWorkflow !== "" &&
      upstream.triggering_actor?.id === ACTIONS_BOT_ID &&
      Number.isInteger(upstream.run_attempt) &&
      reconciler.attempts(upstream.run_attempt);
    const startedBy = relayed
      ? upstream.event === RELAY_EVENT &&
        Array.isArray(upstream.pull_requests) &&
        upstream.pull_requests.some((entry) => entry?.number === pull.number) &&
        isListedHuman(upstream.actor) &&
        isListedHuman(upstream.triggering_actor)
      : runDispatcherUpstreams.includes(upstream.path) &&
        upstream.event === "pull_request" &&
        vouches(upstream.actor) &&
        (recordedRerun || vouches(upstream.triggering_actor));
    const reviewed =
      String(upstream.id) === found &&
      startedBy &&
      upstream.repository?.full_name === repository &&
      upstream.head_repository?.full_name === repository &&
      upstreamHeadHolds({ upstreamSha: upstream.head_sha, pullSha: pull.head.sha, expectedUpstreamHead, pushedCommit });
    if (!reviewed) {
      throw new Stop("untrusted-actor");
    }
    if (recordedRerun) {
      await verifyRecordedRerun({
        github,
        repository,
        event,
        list,
        deniedIds,
        recorders: [reconciler],
        runId: found,
        runAttempt: String(upstream.run_attempt),
        sleep,
        reconcilerWorkflow,
        refuse: "untrusted-actor",
      });
    }
  }
  return own;
}

async function verifyChain({
  github,
  repository,
  defaultBranch,
  isListedHuman,
  lanesAppId,
  pull,
  dispatcher,
  own,
  allowedEvents,
  dispatcherRunId,
  runId,
  dispatchedWorkflow,
  runDispatcherUpstreams,
  expectedUpstreamHead,
  pushedCommit,
  event,
  list,
  deniedIds,
  reconcilerWorkflow,
  ciStatusRerunWorkflow,
  sleep,
}) {
  const attempt = dispatcher.run_attempt;
  const viaRun = dispatcher.event === "workflow_run";
  const reconciler = reconcilerRecorder(reconcilerWorkflow);
  const recordedDispatcherRerun =
    reconcilerWorkflow !== "" &&
    dispatcher.triggering_actor?.id === ACTIONS_BOT_ID &&
    Number.isInteger(attempt) &&
    reconciler.attempts(attempt);
  const trusted =
    expectedUpstreamHead === "" &&
    pushedCommit === "" &&
    own.path === dispatchedWorkflow &&
    own.event === "workflow_dispatch" &&
    allowedEvents.includes(dispatcher.event) &&
    (dispatcher.event !== "workflow_dispatch" || isListedHuman(dispatcher.actor)) &&
    dispatcher.repository?.full_name === repository &&
    dispatcher.head_repository?.full_name === repository &&
    dispatcher.head_branch === defaultBranch &&
    SHA.test(dispatcher.head_sha ?? "") &&
    Number.isInteger(attempt) &&
    attempt >= 1 &&
    (attempt === 1 || isListedHuman(dispatcher.triggering_actor) || recordedDispatcherRerun);
  if (!trusted) {
    throw new Stop("untrusted-actor");
  }
  const created = timeOf(own.created_at);
  const started = timeOf(dispatcher.run_started_at);
  const windowStart = viaRun ? await dispatchJobStart(github, repository, dispatcherRunId, attempt) : started;
  if (!(started <= created && created <= Math.min(timeOf(dispatcher.updated_at), windowStart + WINDOW_MS))) {
    throw new Stop("untrusted-actor");
  }
  await requireOnDefaultBranch(github, repository, defaultBranch, dispatcher.head_sha, "untrusted-actor");
  if (attempt > 1 && !isListedHuman(dispatcher.triggering_actor)) {
    await verifyRecordedRerun({
      github,
      repository,
      event,
      list,
      deniedIds,
      recorders: [reconciler],
      runId: dispatcherRunId,
      runAttempt: String(attempt),
      sleep,
      refuse: "untrusted-actor",
    });
  }
  const found = await requireRecorded({ github, repository, dispatcherRunId, runId, kind: viaRun ? "chain-run" : "chain", sleep });
  if (!viaRun) {
    return;
  }
  const upstream = await readOrRefuse(github, `/repos/${repository}/actions/runs/${found.upstream}`);
  const vouches = (user) => Number.isInteger(user?.id) && (user.id === lanesAppId || isListedHuman(user));
  const upstreamRecorders = [reconciler, ciStatusRerunRecorder(ciStatusRerunWorkflow)].filter((recorder) => recorder.workflow !== "");
  const recordedRerun =
    upstream.triggering_actor?.id === ACTIONS_BOT_ID &&
    Number.isInteger(upstream.run_attempt) &&
    upstreamRecorders.some((recorder) => recorder.attempts(upstream.run_attempt));
  const reviewed =
    String(upstream.id) === found.upstream &&
    runDispatcherUpstreams.includes(upstream.path) &&
    upstream.event === "pull_request" &&
    vouches(upstream.actor) &&
    (recordedRerun || vouches(upstream.triggering_actor)) &&
    upstream.repository?.full_name === repository &&
    upstream.head_repository?.full_name === repository &&
    upstream.head_sha === found.sha &&
    found.sha === pull.head.sha;
  if (!reviewed) {
    throw new Stop("untrusted-actor");
  }
  if (recordedRerun) {
    await verifyRecordedRerun({
      github,
      repository,
      event,
      list,
      deniedIds,
      recorders: upstreamRecorders,
      runId: found.upstream,
      runAttempt: String(upstream.run_attempt),
      sleep,
      refuse: "untrusted-actor",
    });
  }
}

async function dispatchJobStart(github, repository, dispatcherRunId, attempt) {
  const body = await readOrRefuse(github, `/repos/${repository}/actions/runs/${dispatcherRunId}/jobs?per_page=100`);
  const jobs = Array.isArray(body.jobs)
    ? body.jobs.filter(
        (job) =>
          job?.name === DISPATCH_JOB &&
          String(job.run_id) === dispatcherRunId &&
          job.run_attempt === attempt &&
          job.status !== "queued" &&
          !Number.isNaN(timeOf(job.started_at)),
      )
    : [];
  if (jobs.length !== 1) {
    throw new Stop("untrusted-actor");
  }
  return timeOf(jobs[0].started_at);
}

function upstreamHeadHolds({ upstreamSha, pullSha, expectedUpstreamHead, pushedCommit }) {
  if (expectedUpstreamHead === "") {
    return upstreamSha === pullSha;
  }
  return upstreamSha === expectedUpstreamHead && (pullSha === expectedUpstreamHead || (pushedCommit !== "" && pullSha === pushedCommit));
}

function checkDispatchedRerunner({ ids }, deniedIds, own) {
  const rerunner = own.triggering_actor;
  const trusted =
    Number.isInteger(rerunner?.id) &&
    !deniedIds.has(rerunner.id) &&
    ((rerunner.id === ACTIONS_BOT_ID && own.run_attempt === 1) || ids.has(rerunner.id));
  if (!trusted) {
    throw new Stop("untrusted-rerunner");
  }
}

async function verifyRecordedRerun({ github, repository, event, list, deniedIds, recorders, runId, runAttempt, sleep, reconcilerWorkflow = "", refuse = "untrusted-rerunner" }) {
  const defaultBranch = event.repository?.default_branch;
  const attempt = Number(runAttempt);
  const usable = RUN_ATTEMPT.test(runAttempt) ? recorders.filter((recorder) => recorder.workflow !== "" && recorder.attempts(attempt)) : [];
  if (
    deniedIds.has(ACTIONS_BOT_ID) ||
    !RUN_ID.test(runId) ||
    usable.length === 0 ||
    typeof defaultBranch !== "string" ||
    !HEAD_REF.test(defaultBranch)
  ) {
    throw new Stop(refuse);
  }
  const own = await readOrRefuse(github, `/repos/${repository}/actions/runs/${runId}/attempts/${attempt}`, refuse);
  const ownStarted = timeOf(own.run_started_at);
  if (
    String(own.id) !== runId ||
    own.run_attempt !== attempt ||
    own.triggering_actor?.id !== ACTIONS_BOT_ID ||
    own.repository?.full_name !== repository ||
    !SHA.test(own.head_sha ?? "") ||
    Number.isNaN(ownStarted)
  ) {
    throw new Stop(refuse);
  }
  const isListedHuman = listedHuman(list, deniedIds);
  const readListing = (apiPath) => readOrRefuse(github, apiPath, refuse);
  const candidates = new Map();
  const vouches = async (artifact, recorder, name) => {
    const recorded = timeOf(artifact?.created_at);
    if (
      !isPlainObject(artifact) ||
      artifact.name !== name ||
      artifact.expired !== false ||
      !Number.isSafeInteger(artifact.workflow_run?.id) ||
      !(recorded <= ownStarted)
    ) {
      return false;
    }
    const count = candidates.get(name) ?? 0;
    if (count >= RECORD_MAX_CANDIDATES) {
      console.log(`check-trusted-trigger: re-run record ${name}: over ${RECORD_MAX_CANDIDATES} candidate runs (run ${runId})`);
      return null;
    }
    candidates.set(name, count + 1);
    let run;
    try {
      run = await readOrRefuse(github, `/repos/${repository}/actions/runs/${artifact.workflow_run.id}`, refuse);
    } catch {
      return false;
    }
    const started = timeOf(run.run_started_at);
    const trusted =
      run.id === artifact.workflow_run.id &&
      run.repository?.full_name === repository &&
      run.path === recorder.workflow &&
      run.head_branch === defaultBranch &&
      recorder.started(run, isListedHuman) &&
      SHA.test(run.head_sha ?? "") &&
      Number.isInteger(run.run_attempt) &&
      run.run_attempt >= 1 &&
      started <= ownStarted &&
      (recorder.fromRecord ? started <= recorded && ownStarted <= recorded + WINDOW_MS : ownStarted <= started + WINDOW_MS);
    if (!trusted) {
      return false;
    }
    if (
      run.run_attempt !== 1 &&
      !isListedHuman(run.triggering_actor) &&
      !(await reconcilerRecordVouches({ github, repository, defaultBranch, list, deniedIds, reconcilerWorkflow, runId: run.id, runAttempt: run.run_attempt, sleep }))
    ) {
      return false;
    }
    await requireOnDefaultBranch(github, repository, defaultBranch, run.head_sha, refuse);
    return true;
  };
  for (let read = 0; read < 2; read += 1) {
    if (read > 0) {
      console.log(`check-trusted-trigger: re-run record: absent, re-read (run ${runId})`);
      await sleep(RECORD_WAIT_MS);
    }
    for (const [index, recorder] of usable.entries()) {
      const name = recorder.name(runId, attempt, own.head_sha);
      const listingPath = `/repos/${repository}/actions/artifacts?name=${name}&per_page=100`;
      pages: for (let page = 1; page <= RECORD_MAX_PAGES; page += 1) {
        const body = await readListing(`${listingPath}&page=${page}`);
        if (!Array.isArray(body.artifacts)) {
          throw new Stop(refuse);
        }
        for (const artifact of body.artifacts) {
          const verdict = await vouches(artifact, recorder, name);
          if (verdict === true) {
            return;
          }
          if (verdict === null) {
            if (index === usable.length - 1) {
              throw new Stop(refuse);
            }
            break pages;
          }
        }
        if (body.artifacts.length < 100) {
          break;
        }
      }
    }
  }
  throw new Stop(refuse);
}

export async function reconcilerRecordVouches({ github, repository, defaultBranch, list, deniedIds, reconcilerWorkflow, runId, runAttempt = RERUN_ATTEMPT, sleep = defaultSleep }) {
  if (reconcilerWorkflow === "") {
    return false;
  }
  try {
    await verifyRecordedRerun({
      github,
      repository,
      event: { repository: { default_branch: defaultBranch } },
      list,
      deniedIds,
      recorders: [reconcilerRecorder(reconcilerWorkflow)],
      runId: String(runId),
      runAttempt: String(runAttempt),
      sleep,
    });
    return true;
  } catch (error) {
    if (error instanceof Stop) {
      return false;
    }
    throw error;
  }
}

function parseAppLabels(appLabel) {
  return String(appLabel ?? "")
    .split(/[\s,]+/)
    .map((s) => s.trim())
    .filter(Boolean);
}

/**
 * Resolve `Work status` field-id and option-id from trusted config checked out
 * from main (`.github/lane-config.json` `issueStatus` or `pr-pipeline.yaml`
 * `models.issue-status`), requiring no org-level API scope on GITHUB_TOKEN.
 */
function resolveAppFieldFromConfig(configPath, appFieldName) {
  if (!configPath || appFieldName.name !== "Work status") {
    throw new Stop("list-unreadable");
  }
  let text;
  try {
    text = readFileSync(configPath, "utf8");
  } catch {
    throw new Stop("list-unreadable");
  }
  if (configPath.endsWith(".json")) {
    let doc;
    try {
      doc = JSON.parse(text);
    } catch {
      throw new Stop("list-unreadable");
    }
    const status = doc?.issueStatus;
    const rawFieldId = String(status?.["field-id"] ?? "");
    const fieldId = /^[1-9][0-9]{0,14}$/.test(rawFieldId) ? rawFieldId : null;
    const options = status?.options && typeof status.options === "object" && !Array.isArray(status.options) ? status.options : null;
    let optionId = null;
    if (options) {
      for (const [id, name] of Object.entries(options)) {
        if (/^[1-9][0-9]{0,14}$/.test(id) && name === appFieldName.option) {
          optionId = id;
          break;
        }
      }
    }
    if (!fieldId || !optionId) throw new Stop("list-unreadable");
    return { id: fieldId, option: optionId };
  }
  const lines = text.split(/\r?\n/);
  let inIssueStatus = false;
  let inOptions = false;
  let fieldId = null;
  let optionId = null;
  for (const raw of lines) {
    const line = raw.replace(/#.*$/, "");
    if (!inIssueStatus) {
      if (/^ {2}issue-status:\s*$/.test(line)) inIssueStatus = true;
      continue;
    }
    if (/^\S|^ {2}\S/.test(line)) break;
    const fid = /^ {4}field-id:\s*"?([1-9][0-9]{0,14})"?\s*$/.exec(line);
    if (fid) {
      fieldId = fid[1];
      inOptions = false;
      continue;
    }
    if (/^ {4}options:\s*$/.test(line)) {
      inOptions = true;
      continue;
    }
    if (/^ {4}\S/.test(line)) {
      inOptions = false;
      continue;
    }
    if (inOptions) {
      const opt = /^ {6}"?([1-9][0-9]{0,14})"?\s*:\s*([A-Za-z0-9_-]+)\s*$/.exec(line);
      if (opt && opt[2] === appFieldName.option) optionId = opt[1];
    }
  }
  if (!fieldId || !optionId) throw new Stop("list-unreadable");
  return { id: fieldId, option: optionId };
}

function appTrigger(event, appLabel, appField) {
  const labels = parseAppLabels(appLabel);
  if (labels.length > 0 && event.action === "labeled" && labels.includes(event.label?.name)) {
    return event.label.name;
  }
  if (
    appField !== null &&
    event.action === "field_added" &&
    String(event.issue_field?.id ?? "") === appField.id &&
    String(event.issue_field_value?.option?.id ?? "") === appField.option
  ) {
    return `field ${appField.id} option ${appField.option}`;
  }
  return null;
}

async function checkAppLabel({ github, repository, event, list, deniedIds, lanesAppId, appLabel, appField, appFieldName, appFieldConfig, runId, runAttempt }) {
  let effectiveField = appField;
  if (effectiveField === null && appFieldName !== null && event.action === "field_added") {
    effectiveField = resolveAppFieldFromConfig(appFieldConfig, appFieldName);
  }
  const trigger = appTrigger(event, appLabel, effectiveField);
  if (trigger === null) {
    throw new Stop("bot-actor");
  }
  if (!PR_NUMBER.test(String(event.issue?.number ?? ""))) {
    throw new Stop("untrusted-actor");
  }
  console.log(`check-trusted-trigger: ${trigger} from the lanes App`);
  const rerunnerId = await readRerunner(github, repository, runId, runAttempt);
  const isApp = rerunnerId === lanesAppId && list.ids.has(rerunnerId);
  if (!isApp && (!list.humans.has(rerunnerId) || deniedIds.has(rerunnerId))) {
    throw new Stop("untrusted-rerunner");
  }
  return { ...stopped("ok"), proceed: "true" };
}

async function evaluateActors({ github, repository, eventName, event, list, deniedIds, requireKind, lanesAppId, appLabel, appField, appFieldName = null, appFieldConfig = "", botSenderIds = new Set(), trustedWorkflowRunPath = "", trustedWorkflowRunJob = "", issueAuthor = false, runId, runAttempt }) {
  if (eventName === "workflow_run" && trustedWorkflowRunPath !== "") {
    return checkTrustedWorkflowRun({ github, repository, event, list, deniedIds, requireKind, lanesAppId, trustedWorkflowRunPath, trustedWorkflowRunJob, runId, runAttempt, helpers: { readOrRefuse, requireOnDefaultBranch, readRerunner, Stop, stopped } });
  }
  if (eventName !== "workflow_dispatch" && eventName !== "issues" && eventName !== "push") {
    throw new Stop("no-pr");
  }
  if (eventName === "issues" && issueAuthor && (event.action !== "opened" || !Number.isInteger(event.sender?.id) || event.sender.id !== event.issue?.user?.id)) {
    throw new Stop("untrusted-actor");
  }
  if (
    eventName === "issues" &&
    requireKind === "human" &&
    (parseAppLabels(appLabel).length > 0 || appField !== null || appFieldName !== null) &&
    lanesAppId !== null &&
    event.sender?.id === lanesAppId
  ) {
    return checkAppLabel({ github, repository, event, list, deniedIds, lanesAppId, appLabel, appField, appFieldName, appFieldConfig, runId, runAttempt });
  }
  const pool = requireKind === "human" ? list.humans : list.ids;
  if (eventName !== "push") {
    if (Number.isInteger(event.sender?.id) && deniedIds.has(event.sender.id)) {
      throw new Stop("bot-actor");
    }
    if (!isListed(pool, event.sender) && !(event.sender?.type === "Bot" && isListed(botSenderIds, event.sender))) {
      throw new Stop("untrusted-actor");
    }
  }
  const first = String(runAttempt) === "1" && eventName !== "push";
  const rerunPool = first && botSenderIds.has(event.sender?.id) ? new Set([...pool, event.sender.id]) : pool;
  await checkRerunner({ github, repository, runId, runAttempt, pool: rerunPool, deniedIds });
  return { ...stopped("ok"), proceed: "true" };
}

export async function evaluateTrigger({
  eventName,
  event,
  repository,
  list,
  deniedIds = new Set(),
  triggeringActor = "",
  prNumber,
  dispatcherRunId = "",
  dispatcherWorkflow = "",
  runDispatcherWorkflow = "",
  runDispatcherUpstreams = [],
  runDispatcherRelay = "",
  expectedUpstreamHead = "",
  pushedCommit = "",
  lanesAppId = null,
  requirePr = "true",
  requireKind = "",
  appLabel = "",
  appField = null,
  appFieldName = null,
  appFieldConfig = "",
  botSenderIds = new Set(),
  trustedWorkflowRunPath = "",
  trustedWorkflowRunJob = "",
  issueAuthor = false,
  runId = "",
  runAttempt = "",
  reconcilerWorkflow = "",
  ciStatusRerunWorkflow = "",
  dispatchedWorkflow = "",
  chains = DISPATCH_CHAINS,
  github,
  sleep = defaultSleep,
  attemptTimeoutMs,
}) {
  const { ids } = list;
  if (typeof repository !== "string" || !repository.includes("/") || (requireKind !== "" && requireKind !== "human")) {
    throw new Stop("no-pr");
  }
  if (requirePr === "false") {
    return evaluateActors({ github, repository, eventName, event, list, deniedIds, requireKind, lanesAppId, appLabel, appField, appFieldName, appFieldConfig, botSenderIds, trustedWorkflowRunPath, trustedWorkflowRunJob, issueAuthor, runId, runAttempt });
  }
  if (requirePr !== "true") {
    throw new Stop("no-pr");
  }
  let pull;
  let actors = [event.sender];
  if (eventName === "pull_request") {
    pull = event.pull_request;
    if (!isPlainObject(pull)) {
      throw new Stop("no-pr");
    }
  } else if (eventName === "workflow_dispatch") {
    if (!PR_NUMBER.test(prNumber ?? "")) {
      throw new Stop("no-pr");
    }
    pull = await fetchPull(github, repository, prNumber, sleep);
  } else if (eventName === "workflow_run") {
    const run = event.workflow_run;
    if (run?.head_repository?.full_name !== repository) {
      throw new Stop("fork");
    }
    actors = [event.sender, run.actor, run.triggering_actor];
    pull = await resolveRunPull(github, repository, run, attemptTimeoutMs);
  } else {
    throw new Stop("no-pr");
  }
  if (pull.head?.repo?.full_name !== repository) {
    throw new Stop("fork");
  }
  if (
    !HEAD_REF.test(pull.head.ref ?? "") ||
    !SHA.test(pull.head.sha ?? "") ||
    !SHA.test(pull.base?.sha ?? "")
  ) {
    throw new Stop("no-pr");
  }
  const baseSha = trustedBaseSha(pull, event.repository?.default_branch);
  if (baseSha === "") {
    throw new Stop("untrusted-base");
  }
  if (actors.some((actor) => Number.isInteger(actor?.id) && deniedIds.has(actor.id))) {
    throw new Stop("bot-actor");
  }
  if (
    eventName === "workflow_dispatch" &&
    event.sender?.id === ACTIONS_BOT_ID &&
    dispatcherRunId !== ""
  ) {
    const own = await verifyDispatcher({
      github,
      repository,
      event,
      list,
      deniedIds,
      pull,
      dispatcherRunId,
      dispatcherWorkflow,
      runDispatcherWorkflow,
      runDispatcherUpstreams,
      runDispatcherRelay,
      expectedUpstreamHead,
      pushedCommit,
      lanesAppId,
      dispatchedWorkflow,
      reconcilerWorkflow,
      ciStatusRerunWorkflow,
      runId,
      chains,
      sleep,
    });
    checkDispatchedRerunner(list, deniedIds, own);
  } else if (expectedUpstreamHead !== "" || pushedCommit !== "") {
    throw new Stop("untrusted-actor");
  } else {
    const upstream = eventName === "workflow_run" ? event.workflow_run : undefined;
    const recorders = [reconcilerRecorder(reconcilerWorkflow), ciStatusRerunRecorder(ciStatusRerunWorkflow)].filter(
      (recorder) => recorder.workflow !== "",
    );
    const upstreamRerun =
      upstream?.triggering_actor?.id === ACTIONS_BOT_ID &&
      Number.isInteger(upstream.run_attempt) &&
      recorders.some((recorder) => recorder.attempts(upstream.run_attempt));
    const vouched = upstreamRerun ? [event.sender, upstream.actor] : actors;
    if (!vouched.every((actor) => isListed(ids, actor))) {
      throw new Stop("untrusted-actor");
    }
    if (upstreamRerun) {
      await verifyRecordedRerun({
        github,
        repository,
        event,
        list,
        deniedIds,
        recorders,
        runId: String(upstream.id),
        runAttempt: String(upstream.run_attempt),
        sleep,
        reconcilerWorkflow,
        refuse: "untrusted-actor",
      });
    }
    if (reconcilerWorkflow !== "" && String(triggeringActor).toLowerCase() === "github-actions[bot]") {
      const reconciler = [reconcilerRecorder(reconcilerWorkflow)];
      await verifyRecordedRerun({ github, repository, event, list, deniedIds, recorders: reconciler, runId, runAttempt, sleep, reconcilerWorkflow });
    } else {
      await checkRerunner({ github, repository, runId, runAttempt, pool: ids, deniedIds });
    }
  }
  if (!isListed(ids, pull.user)) {
    throw new Stop("untrusted-author");
  }
  return {
    proceed: "true",
    reason: "ok",
    "pr-number": String(pull.number),
    "head-ref": pull.head.ref,
    "head-sha": pull.head.sha,
    "base-sha": baseSha,
    "pr-base-sha": pull.base.sha,
  };
}

function trustedBaseSha(pull, defaultBranch) {
  if (typeof defaultBranch !== "string" || !HEAD_REF.test(defaultBranch)) {
    return "";
  }
  if (pull.base.ref === defaultBranch) {
    return pull.base.sha;
  }
  const stackBase = pull.stack?.base;
  return isPlainObject(stackBase) && stackBase.ref === defaultBranch && SHA.test(stackBase.sha ?? "") ? stackBase.sha : "";
}

function stopped(reason) {
  return {
    proceed: "false",
    reason,
    "pr-number": "",
    "head-ref": "",
    "head-sha": "",
    "base-sha": "",
    "pr-base-sha": "",
  };
}

export async function main({ env = process.env, github, sleep = defaultSleep, attemptTimeoutMs, chains = DISPATCH_CHAINS } = {}) {
  let result;
  try {
    let list;
    let deniedIds;
    let botSenderIds;
    try {
      list = loadTrustedList(trustedListPath(env, env.TRUSTED_ACTORS_PATH));
      deniedIds = parseDeniedIds(env.DENIED_ACTOR_IDS);
      botSenderIds = parseDeniedIds(env.BOT_SENDER_IDS ?? "");
    } catch {
      throw new Stop("list-unreadable");
    }
    let event;
    try {
      event = JSON.parse(readFileSync(env.EVENT_PATH, "utf8"));
    } catch {
      throw new Stop("no-pr");
    }
    result = await evaluateTrigger({
      eventName: env.EVENT_NAME,
      event,
      repository: env.REPOSITORY,
      list,
      deniedIds,
      triggeringActor: env.TRIGGERING_ACTOR ?? "",
      prNumber: env.PR_NUMBER,
      dispatcherRunId: env.DISPATCHER_RUN_ID ?? "",
      dispatcherWorkflow: env.DISPATCHER_WORKFLOW ?? "",
      runDispatcherWorkflow: env.RUN_DISPATCHER_WORKFLOW ?? "",
      runDispatcherUpstreams: (env.RUN_DISPATCHER_UPSTREAMS ?? "").split(/\s+/).filter(Boolean),
      runDispatcherRelay: env.RUN_DISPATCHER_RELAY ?? "",
      expectedUpstreamHead: env.EXPECTED_UPSTREAM_HEAD ?? "",
      pushedCommit: env.PUSHED_COMMIT ?? "",
      lanesAppId: ENV_ID.test(env.LANES_APP_ID ?? "") ? Number(env.LANES_APP_ID) : null,
      requirePr: env.REQUIRE_PR ?? "true",
      requireKind: env.REQUIRE_KIND ?? "",
      appLabel: env.APP_LABEL ?? "",
      appField:
        ENV_ID.test(env.APP_FIELD_ID ?? "") && ENV_ID.test(env.APP_FIELD_OPTION ?? "")
          ? { id: env.APP_FIELD_ID, option: env.APP_FIELD_OPTION }
          : null,
      appFieldName:
        (env.APP_FIELD_NAME ?? "").trim() !== "" && (env.APP_FIELD_OPTION_NAME ?? "").trim() !== ""
          ? { name: env.APP_FIELD_NAME.trim(), option: env.APP_FIELD_OPTION_NAME.trim() }
          : null,
      appFieldConfig: (env.APP_FIELD_CONFIG ?? "").trim(),
      botSenderIds,
      trustedWorkflowRunPath: (env.TRUSTED_WORKFLOW_RUN_PATH ?? "").trim(),
      trustedWorkflowRunJob: (env.TRUSTED_WORKFLOW_RUN_JOB ?? "").trim(),
      issueAuthor: env.ISSUE_AUTHOR === "true",
      dispatchedWorkflow: env.DISPATCHED_WORKFLOW ?? "",
      runId: env.GITHUB_RUN_ID ?? "",
      runAttempt: env.GITHUB_RUN_ATTEMPT ?? "",
      reconcilerWorkflow: env.RECONCILER_WORKFLOW ?? "",
      ciStatusRerunWorkflow: env.CI_STATUS_RERUN_WORKFLOW ?? "",
      github: github ?? createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL }),
      chains,
      sleep,
      attemptTimeoutMs,
    });
  } catch (error) {
    const stop = error instanceof Stop;
    if (!stop) {
      console.log(`check-trusted-trigger: unexpected ${error?.name ?? "error"}; stopping`);
    }
    const fault = stop ? error.fault : isFault(error);
    result = stopped(env.FAULT_REASON === "true" && fault ? FAULT_REASON : stop ? error.reason : "no-pr");
  }
  try {
    writeOutputs(result, env.GITHUB_OUTPUT);
  } catch {
    console.log("check-trusted-trigger: could not write outputs; the lane stays stopped");
  }
  console.log(`check-trusted-trigger: proceed=${result.proceed} reason=${result.reason}`);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  await main();
}
