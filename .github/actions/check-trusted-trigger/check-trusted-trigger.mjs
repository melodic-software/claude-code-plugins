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
const TARGET_DISPATCHED = ".github/workflows/on-pull-request-unblock.yml";
const TARGET_RECORD_NAME = /^pr-unblock-target-dispatched-([0-9a-f]{40})-([1-9][0-9]{0,14})$/;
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
  if (kind !== "push") {
    const match = (kind === "run" ? RUN_RECORD_NAME : TARGET_RECORD_NAME).exec(name);
    return match !== null && match[2] === runId ? match[1] : null;
  }
  return RECORD_NAME.test(name) && name.slice(RECORD_PREFIX.length).split("-").includes(runId)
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

function hasValidDispatcherInputs({ dispatcherRunId, runId, dispatchedWorkflow, defaultBranch, eventRef }) {
  return (
    RUN_ID.test(dispatcherRunId) &&
    RUN_ID.test(runId) &&
    dispatchedWorkflow !== "" &&
    typeof defaultBranch === "string" &&
    HEAD_REF.test(defaultBranch) &&
    eventRef === `refs/heads/${defaultBranch}`
  );
}

function dispatcherTargetsPull(dispatcher, pullNumber, defaultBranch, repositoryId) {
  return (
    Number.isInteger(repositoryId) &&
    typeof dispatcher.head_branch === "string" &&
    Array.isArray(dispatcher.pull_requests) &&
    dispatcher.pull_requests.some(
      (entry) =>
        entry?.number === pullNumber &&
        entry.base?.ref === defaultBranch &&
        entry.base?.repo?.id === repositoryId &&
        entry.head?.repo?.id === repositoryId &&
        entry.head?.ref === dispatcher.head_branch,
    )
  );
}

function dispatcherMatchesEventAndBranch({
  dispatcher,
  own,
  repository,
  defaultBranch,
  pullNumber,
  repositoryId,
  viaRun,
  viaTarget,
  isListedHuman,
  vouches,
}) {
  if (viaTarget) {
    return (
      own.path === TARGET_DISPATCHED &&
      dispatcher.head_repository?.full_name === repository &&
      dispatcherTargetsPull(dispatcher, pullNumber, defaultBranch, repositoryId) &&
      vouches(dispatcher.actor) &&
      vouches(dispatcher.triggering_actor)
    );
  }
  if (dispatcher.head_branch !== defaultBranch) {
    return false;
  }
  if (viaRun) {
    return true;
  }
  return DISPATCHER_EVENTS.has(dispatcher.event) && (dispatcher.event !== "workflow_dispatch" || isListedHuman(dispatcher.actor));
}

function isTrustedDispatcherRun({
  own,
  dispatcher,
  expectedPath,
  repository,
  defaultBranch,
  pullNumber,
  repositoryId,
  viaRun,
  viaTarget,
  windowStart,
  isListedHuman,
  vouches,
  dispatchedWorkflow,
}) {
  const created = timeOf(own.created_at);
  const started = timeOf(dispatcher.run_started_at);
  const attempt = dispatcher.run_attempt;
  return (
    own.path === dispatchedWorkflow &&
    own.event === "workflow_dispatch" &&
    dispatcher.repository?.full_name === repository &&
    expectedPath !== "" &&
    dispatcher.path === expectedPath &&
    dispatcherMatchesEventAndBranch({
      dispatcher,
      own,
      repository,
      defaultBranch,
      pullNumber,
      repositoryId,
      viaRun,
      viaTarget,
      isListedHuman,
      vouches,
    }) &&
    SHA.test(dispatcher.head_sha ?? "") &&
    Number.isInteger(attempt) &&
    attempt >= 1 &&
    (attempt === 1 || isListedHuman(dispatcher.triggering_actor)) &&
    started <= created &&
    created <= Math.min(timeOf(dispatcher.updated_at), windowStart + WINDOW_MS)
  );
}

function hasInvalidExpectedHead({ viaRun, expectedUpstreamHead, pushedCommit }) {
  const badExpected = expectedUpstreamHead !== "" && (!viaRun || !SHA.test(expectedUpstreamHead));
  const badPushed = pushedCommit !== "" && (expectedUpstreamHead === "" || !SHA.test(pushedCommit));
  return badExpected || badPushed;
}

function dispatcherKind(viaRun, viaTarget) {
  if (viaRun) return "run";
  if (viaTarget) return "target";
  return "push";
}

function upstreamStartedBy({ upstream, pullNumber, runDispatcherUpstreams, relayed, recordedRerun, isListedHuman, vouches }) {
  if (relayed) {
    return (
      upstream.event === RELAY_EVENT &&
      Array.isArray(upstream.pull_requests) &&
      upstream.pull_requests.some((entry) => entry?.number === pullNumber) &&
      isListedHuman(upstream.actor) &&
      isListedHuman(upstream.triggering_actor)
    );
  }
  return (
    runDispatcherUpstreams.includes(upstream.path) &&
    upstream.event === "pull_request" &&
    vouches(upstream.actor) &&
    (recordedRerun || vouches(upstream.triggering_actor))
  );
}

async function verifyRunDispatcherUpstream({
  github,
  repository,
  event,
  list,
  deniedIds,
  pull,
  found,
  runDispatcherUpstreams,
  runDispatcherRelay,
  expectedUpstreamHead,
  pushedCommit,
  reconcilerWorkflow,
  isListedHuman,
  vouches,
  sleep,
}) {
  const upstream = await readOrRefuse(github, `/repos/${repository}/actions/runs/${found}`);
  const relayed = runDispatcherRelay !== "" && upstream.path === runDispatcherRelay;
  const reconciler = reconcilerRecorder(reconcilerWorkflow);
  const recordedRerun =
    !relayed &&
    reconcilerWorkflow !== "" &&
    upstream.triggering_actor?.id === ACTIONS_BOT_ID &&
    Number.isInteger(upstream.run_attempt) &&
    reconciler.attempts(upstream.run_attempt);
  const reviewed =
    String(upstream.id) === found &&
    upstreamStartedBy({ upstream, pullNumber: pull.number, runDispatcherUpstreams, relayed, recordedRerun, isListedHuman, vouches }) &&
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
  runId,
  sleep,
}) {
  const defaultBranch = event.repository?.default_branch;
  if (!hasValidDispatcherInputs({ dispatcherRunId, runId, dispatchedWorkflow, defaultBranch, eventRef: event.ref })) {
    throw new Stop("untrusted-actor");
  }
  const isListedHuman = listedHuman(list, deniedIds);
  const dispatcher = await readOrRefuse(github, `/repos/${repository}/actions/runs/${dispatcherRunId}`);
  const own = await readOrRefuse(github, `/repos/${repository}/actions/runs/${runId}`);
  const viaRun = dispatcher.event === "workflow_run";
  const viaTarget = dispatcher.event === TARGET_EVENT;
  const windowStart = viaRun
    ? await dispatchJobStart(github, repository, dispatcherRunId, dispatcher.run_attempt)
    : timeOf(dispatcher.run_started_at);
  const expectedPath = viaRun ? runDispatcherWorkflow : dispatcherWorkflow;
  const vouches = (user) => Number.isInteger(user?.id) && (user.id === lanesAppId || isListedHuman(user));
  const trusted = isTrustedDispatcherRun({
    own,
    dispatcher,
    expectedPath,
    repository,
    defaultBranch,
    pullNumber: pull.number,
    repositoryId: event.repository?.id,
    viaRun,
    viaTarget,
    windowStart,
    isListedHuman,
    vouches,
    dispatchedWorkflow,
  });
  if (!trusted) {
    throw new Stop("untrusted-actor");
  }
  if (!viaTarget) {
    await requireOnDefaultBranch(github, repository, defaultBranch, dispatcher.head_sha, "untrusted-actor");
  }
  if (hasInvalidExpectedHead({ viaRun, expectedUpstreamHead, pushedCommit })) {
    throw new Stop("untrusted-actor");
  }
  const kind = dispatcherKind(viaRun, viaTarget);
  const found = await requireRecorded({ github, repository, dispatcherRunId, runId, kind, sleep });
  if (viaTarget) {
    await requireOnDefaultBranch(github, repository, defaultBranch, found, "untrusted-actor");
  }
  if (viaRun) {
    await verifyRunDispatcherUpstream({
      github,
      repository,
      event,
      list,
      deniedIds,
      pull,
      found,
      runDispatcherUpstreams,
      runDispatcherRelay,
      expectedUpstreamHead,
      pushedCommit,
      reconcilerWorkflow,
      isListedHuman,
      vouches,
      sleep,
    });
  }
  return own;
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

function isValidRecordedRerunAttempt({ own, runId, attempt, repository, ownStarted }) {
  return (
    String(own.id) === runId &&
    own.run_attempt === attempt &&
    own.triggering_actor?.id === ACTIONS_BOT_ID &&
    own.repository?.full_name === repository &&
    SHA.test(own.head_sha ?? "") &&
    !Number.isNaN(ownStarted)
  );
}

function isCandidateRerunArtifact(artifact, name, ownStarted) {
  const recorded = timeOf(artifact?.created_at);
  return (
    isPlainObject(artifact) &&
    artifact.name === name &&
    artifact.expired === false &&
    Number.isSafeInteger(artifact.workflow_run?.id) &&
    recorded <= ownStarted
  );
}

function isTrustedRecordingRun({ run, artifact, recorder, repository, defaultBranch, ownStarted, recorded, isListedHuman }) {
  const started = timeOf(run.run_started_at);
  const withinWindow = recorder.fromRecord
    ? started <= recorded && ownStarted <= recorded + WINDOW_MS
    : ownStarted <= started + WINDOW_MS;
  return (
    run.id === artifact.workflow_run.id &&
    run.repository?.full_name === repository &&
    run.path === recorder.workflow &&
    run.head_branch === defaultBranch &&
    recorder.started(run, isListedHuman) &&
    SHA.test(run.head_sha ?? "") &&
    Number.isInteger(run.run_attempt) &&
    run.run_attempt >= 1 &&
    started <= ownStarted &&
    withinWindow
  );
}

async function isRecordingRunRerunTrusted({
  github,
  repository,
  defaultBranch,
  list,
  deniedIds,
  reconcilerWorkflow,
  run,
  isListedHuman,
  sleep,
}) {
  if (run.run_attempt === 1 || isListedHuman(run.triggering_actor)) {
    return true;
  }
  return reconcilerRecordVouches({
    github,
    repository,
    defaultBranch,
    list,
    deniedIds,
    reconcilerWorkflow,
    runId: run.id,
    runAttempt: run.run_attempt,
    sleep,
  });
}

async function checkRerunArtifact({
  github,
  repository,
  defaultBranch,
  list,
  deniedIds,
  reconcilerWorkflow,
  ownStarted,
  runId,
  refuse,
  isListedHuman,
  candidates,
  sleep,
  artifact,
  recorder,
  name,
}) {
  if (!isCandidateRerunArtifact(artifact, name, ownStarted)) {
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
  const recorded = timeOf(artifact.created_at);
  if (!isTrustedRecordingRun({ run, artifact, recorder, repository, defaultBranch, ownStarted, recorded, isListedHuman })) {
    return false;
  }
  const rerunTrusted = await isRecordingRunRerunTrusted({
    github,
    repository,
    defaultBranch,
    list,
    deniedIds,
    reconcilerWorkflow,
    run,
    isListedHuman,
    sleep,
  });
  if (!rerunTrusted) {
    return false;
  }
  await requireOnDefaultBranch(github, repository, defaultBranch, run.head_sha, refuse);
  return true;
}

async function searchArtifactPage(artifacts, recorder, name, checkArtifact) {
  for (const artifact of artifacts) {
    const verdict = await checkArtifact(artifact, recorder, name);
    if (verdict !== false) {
      return verdict;
    }
  }
  return false;
}

async function searchRecorderArtifacts({ readListing, listingPath, recorder, name, checkArtifact, isLastRecorder, refuse }) {
  for (let page = 1; page <= RECORD_MAX_PAGES; page += 1) {
    const body = await readListing(`${listingPath}&page=${page}`);
    if (!Array.isArray(body.artifacts)) {
      throw new Stop(refuse);
    }
    const verdict = await searchArtifactPage(body.artifacts, recorder, name, checkArtifact);
    if (verdict === true) {
      return true;
    }
    if (verdict === null) {
      if (isLastRecorder) {
        throw new Stop(refuse);
      }
      return false;
    }
    if (body.artifacts.length < 100) {
      return false;
    }
  }
  return false;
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
  if (!isValidRecordedRerunAttempt({ own, runId, attempt, repository, ownStarted })) {
    throw new Stop(refuse);
  }
  const isListedHuman = listedHuman(list, deniedIds);
  const readListing = (apiPath) => readOrRefuse(github, apiPath, refuse);
  const candidates = new Map();
  const checkArtifact = (artifact, recorder, name) =>
    checkRerunArtifact({
      github,
      repository,
      defaultBranch,
      list,
      deniedIds,
      reconcilerWorkflow,
      ownStarted,
      runId,
      refuse,
      isListedHuman,
      candidates,
      sleep,
      artifact,
      recorder,
      name,
    });
  for (let read = 0; read < 2; read += 1) {
    if (read > 0) {
      console.log(`check-trusted-trigger: re-run record: absent, re-read (run ${runId})`);
      await sleep(RECORD_WAIT_MS);
    }
    for (const [index, recorder] of usable.entries()) {
      const name = recorder.name(runId, attempt, own.head_sha);
      const listingPath = `/repos/${repository}/actions/artifacts?name=${name}&per_page=100`;
      const found = await searchRecorderArtifacts({
        readListing,
        listingPath,
        recorder,
        name,
        checkArtifact,
        isLastRecorder: index === usable.length - 1,
        refuse,
      });
      if (found) {
        return;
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
 * from main (`.github/automation-lanes.json` `issueStatus` or `pr-pipeline.yaml`
 * `models.issue-status`), requiring no org-level API scope on GITHUB_TOKEN.
 */
function resolveAppFieldFromJson(text, optionName) {
  let doc;
  try {
    doc = JSON.parse(text);
  } catch {
    throw new Stop("list-unreadable");
  }
  const status = doc?.issueStatus;
  const rawFieldId = String(status?.["field-id"] ?? "");
  const fieldId = ENV_ID.test(rawFieldId) ? rawFieldId : null;
  const options = isPlainObject(status?.options) ? status.options : null;
  const match = options
    ? Object.entries(options).find(([id, name]) => ENV_ID.test(id) && name === optionName)
    : undefined;
  const optionId = match?.[0] ?? null;
  if (!fieldId || !optionId) {
    throw new Stop("list-unreadable");
  }
  return { id: fieldId, option: optionId };
}

function stepYamlIssueStatusLine(state, line, optionName) {
  if (!state.inIssueStatus) {
    return /^ {2}issue-status:\s*$/.test(line) ? { ...state, inIssueStatus: true } : state;
  }
  if (/^\S|^ {2}\S/.test(line)) {
    return { ...state, done: true };
  }
  const fid = /^ {4}field-id:\s*"?([1-9][0-9]{0,14})"?\s*$/.exec(line);
  if (fid) {
    return { ...state, fieldId: fid[1], inOptions: false };
  }
  if (/^ {4}options:\s*$/.test(line)) {
    return { ...state, inOptions: true };
  }
  if (/^ {4}\S/.test(line)) {
    return { ...state, inOptions: false };
  }
  if (state.inOptions) {
    const opt = /^ {6}"?([1-9][0-9]{0,14})"?\s*:\s*([A-Za-z0-9_-]+)\s*$/.exec(line);
    if (opt && opt[2] === optionName) {
      return { ...state, optionId: opt[1] };
    }
  }
  return state;
}

function resolveAppFieldFromYaml(text, optionName) {
  let state = { inIssueStatus: false, inOptions: false, fieldId: null, optionId: null, done: false };
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.replace(/#.*$/, "");
    state = stepYamlIssueStatusLine(state, line, optionName);
    if (state.done) {
      break;
    }
  }
  if (!state.fieldId || !state.optionId) {
    throw new Stop("list-unreadable");
  }
  return { id: state.fieldId, option: state.optionId };
}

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
  return configPath.endsWith(".json")
    ? resolveAppFieldFromJson(text, appFieldName.option)
    : resolveAppFieldFromYaml(text, appFieldName.option);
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

function isInvalidIssueAuthor(eventName, issueAuthor, event) {
  return (
    eventName === "issues" &&
    issueAuthor &&
    (event.action !== "opened" || !Number.isInteger(event.sender?.id) || event.sender.id !== event.issue?.user?.id)
  );
}

function isAppLabelActorEvent({ eventName, requireKind, appLabel, appField, appFieldName, lanesAppId, senderId }) {
  return (
    eventName === "issues" &&
    requireKind === "human" &&
    (parseAppLabels(appLabel).length > 0 || appField !== null || appFieldName !== null) &&
    lanesAppId !== null &&
    senderId === lanesAppId
  );
}

function verifyActorSender(event, pool, deniedIds, botSenderIds) {
  if (Number.isInteger(event.sender?.id) && deniedIds.has(event.sender.id)) {
    throw new Stop("bot-actor");
  }
  if (!isListed(pool, event.sender) && !(event.sender?.type === "Bot" && isListed(botSenderIds, event.sender))) {
    throw new Stop("untrusted-actor");
  }
}

async function evaluateActors({ github, repository, eventName, event, list, deniedIds, requireKind, lanesAppId, appLabel, appField, appFieldName = null, appFieldConfig = "", botSenderIds = new Set(), trustedWorkflowRunPath = "", trustedWorkflowRunJob = "", issueAuthor = false, runId, runAttempt }) {
  if (eventName === "workflow_run" && trustedWorkflowRunPath !== "") {
    return checkTrustedWorkflowRun({ github, repository, event, list, deniedIds, requireKind, lanesAppId, trustedWorkflowRunPath, trustedWorkflowRunJob, runId, runAttempt, helpers: { readOrRefuse, requireOnDefaultBranch, readRerunner, Stop, stopped } });
  }
  if (eventName !== "workflow_dispatch" && eventName !== "issues" && eventName !== "push") {
    throw new Stop("no-pr");
  }
  if (isInvalidIssueAuthor(eventName, issueAuthor, event)) {
    throw new Stop("untrusted-actor");
  }
  if (isAppLabelActorEvent({ eventName, requireKind, appLabel, appField, appFieldName, lanesAppId, senderId: event.sender?.id })) {
    return checkAppLabel({ github, repository, event, list, deniedIds, lanesAppId, appLabel, appField, appFieldName, appFieldConfig, runId, runAttempt });
  }
  const pool = requireKind === "human" ? list.humans : list.ids;
  if (eventName !== "push") {
    verifyActorSender(event, pool, deniedIds, botSenderIds);
  }
  const first = String(runAttempt) === "1" && eventName !== "push";
  const rerunPool = first && botSenderIds.has(event.sender?.id) ? new Set([...pool, event.sender.id]) : pool;
  await checkRerunner({ github, repository, runId, runAttempt, pool: rerunPool, deniedIds });
  return { ...stopped("ok"), proceed: "true" };
}

async function resolveEventPullAndActors({ eventName, event, repository, prNumber, github, sleep, attemptTimeoutMs }) {
  if (eventName === "pull_request") {
    if (!isPlainObject(event.pull_request)) {
      throw new Stop("no-pr");
    }
    return { pull: event.pull_request, actors: [event.sender] };
  }
  if (eventName === "workflow_dispatch") {
    if (!PR_NUMBER.test(prNumber ?? "")) {
      throw new Stop("no-pr");
    }
    const pull = await fetchPull(github, repository, prNumber, sleep);
    return { pull, actors: [event.sender] };
  }
  if (eventName === "workflow_run") {
    const run = event.workflow_run;
    if (run?.head_repository?.full_name !== repository) {
      throw new Stop("fork");
    }
    const pull = await resolveRunPull(github, repository, run, attemptTimeoutMs);
    return { pull, actors: [event.sender, run.actor, run.triggering_actor] };
  }
  throw new Stop("no-pr");
}

function verifyPullMetadata(pull, repository, defaultBranch) {
  if (pull.head?.repo?.full_name !== repository) {
    throw new Stop("fork");
  }
  if (!HEAD_REF.test(pull.head.ref ?? "") || !SHA.test(pull.head.sha ?? "") || !SHA.test(pull.base?.sha ?? "")) {
    throw new Stop("no-pr");
  }
  const baseSha = trustedBaseSha(pull, defaultBranch);
  if (baseSha === "") {
    throw new Stop("untrusted-base");
  }
  return baseSha;
}

async function verifyStandardTriggerActors({
  eventName,
  event,
  actors,
  list,
  deniedIds,
  triggeringActor,
  reconcilerWorkflow,
  ciStatusRerunWorkflow,
  github,
  repository,
  runId,
  runAttempt,
  sleep,
}) {
  const { ids } = list;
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
  const { pull, actors } = await resolveEventPullAndActors({ eventName, event, repository, prNumber, github, sleep, attemptTimeoutMs });
  const baseSha = verifyPullMetadata(pull, repository, event.repository?.default_branch);
  if (actors.some((actor) => Number.isInteger(actor?.id) && deniedIds.has(actor.id))) {
    throw new Stop("bot-actor");
  }
  if (eventName === "workflow_dispatch" && event.sender?.id === ACTIONS_BOT_ID && dispatcherRunId !== "") {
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
      runId,
      sleep,
    });
    checkDispatchedRerunner(list, deniedIds, own);
  } else if (expectedUpstreamHead !== "" || pushedCommit !== "") {
    throw new Stop("untrusted-actor");
  } else {
    await verifyStandardTriggerActors({
      eventName,
      event,
      actors,
      list,
      deniedIds,
      triggeringActor,
      reconcilerWorkflow,
      ciStatusRerunWorkflow,
      github,
      repository,
      runId,
      runAttempt,
      sleep,
    });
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

const TRIGGER_OPTION_SPECS = [
  { key: "event-name", envVar: "EVENT_NAME", defaultEnvVar: "OPT_DEFAULT_EVENT_NAME" },
  { key: "event-path", envVar: "EVENT_PATH", defaultEnvVar: "OPT_DEFAULT_EVENT_PATH" },
  { key: "standards-path", envVar: "STANDARDS_DIR", defaultValue: "", dedicatedInput: true },
  { key: "pr-number", envVar: "PR_NUMBER", defaultValue: "" },
  { key: "denied-actor-ids", envVar: "DENIED_ACTOR_IDS", defaultValue: "" },
  { key: "triggering-actor", envVar: "TRIGGERING_ACTOR", defaultEnvVar: "OPT_DEFAULT_TRIGGERING_ACTOR" },
  { key: "dispatcher-run-id", envVar: "DISPATCHER_RUN_ID", defaultValue: "" },
  { key: "dispatcher-workflow", envVar: "DISPATCHER_WORKFLOW", defaultValue: "" },
  { key: "run-dispatcher-workflow", envVar: "RUN_DISPATCHER_WORKFLOW", defaultValue: "" },
  { key: "run-dispatcher-upstreams", envVar: "RUN_DISPATCHER_UPSTREAMS", defaultValue: "" },
  { key: "run-dispatcher-relay", envVar: "RUN_DISPATCHER_RELAY", defaultValue: "" },
  { key: "expected-upstream-head", envVar: "EXPECTED_UPSTREAM_HEAD", defaultValue: "" },
  { key: "pushed-commit", envVar: "PUSHED_COMMIT", defaultValue: "" },
  { key: "lanes-app-id", envVar: "LANES_APP_ID", defaultValue: "", dedicatedInput: true },
  { key: "dispatched-workflow", envVar: "DISPATCHED_WORKFLOW", defaultValue: "" },
  { key: "reconciler-workflow", envVar: "RECONCILER_WORKFLOW", defaultValue: "" },
  { key: "ci-status-rerun-workflow", envVar: "CI_STATUS_RERUN_WORKFLOW", defaultValue: "" },
  { key: "require-kind", envVar: "REQUIRE_KIND", defaultValue: "" },
  { key: "app-label", envVar: "APP_LABEL", defaultValue: "" },
  { key: "app-field-id", envVar: "APP_FIELD_ID", defaultValue: "" },
  { key: "app-field-option", envVar: "APP_FIELD_OPTION", defaultValue: "" },
  { key: "app-field-name", envVar: "APP_FIELD_NAME", defaultValue: "" },
  { key: "app-field-option-name", envVar: "APP_FIELD_OPTION_NAME", defaultValue: "" },
  { key: "app-field-config", envVar: "APP_FIELD_CONFIG", defaultValue: "" },
  { key: "bot-sender-ids", envVar: "BOT_SENDER_IDS", defaultValue: "" },
  { key: "trusted-workflow-run-path", envVar: "TRUSTED_WORKFLOW_RUN_PATH", defaultValue: "" },
  { key: "trusted-workflow-run-job", envVar: "TRUSTED_WORKFLOW_RUN_JOB", defaultValue: "" },
  { key: "issue-author", envVar: "ISSUE_AUTHOR", defaultValue: "" },
  { key: "fault-reason", envVar: "FAULT_REASON", defaultValue: "" },
  { key: "require-pr", envVar: "REQUIRE_PR", defaultValue: "true" },
];

const KNOWN_TRIGGER_OPTION_KEYS = new Set(TRIGGER_OPTION_SPECS.map((spec) => spec.key));

function parseJsonOptionObject(raw, label) {
  let parsed;
  try {
    parsed = JSON.parse(raw);
  } catch (error) {
    throw new Error(`${label} is not valid JSON: ${error instanceof Error ? error.message : String(error)}`);
  }
  if (!isPlainObject(parsed)) {
    throw new Error(`${label} must be a JSON object`);
  }
  if (Object.hasOwn(parsed, "github-token")) {
    throw new Error(`github-token must be passed as a dedicated input, not via ${label}`);
  }
  for (const key of Object.keys(parsed)) {
    if (!KNOWN_TRIGGER_OPTION_KEYS.has(key)) {
      throw new Error(`unknown option "${key}" in ${label}`);
    }
  }
  return parsed;
}

function stringifyOptionValue(value) {
  if (typeof value === "string") return value;
  if (typeof value === "boolean") return value ? "true" : "false";
  if (typeof value === "number") {
    if (!Number.isFinite(value)) throw new Error("option numeric value must be finite");
    return String(value);
  }
  return JSON.stringify(value);
}

function readOptionOverlay(rawEnv) {
  const payloadPath = (rawEnv.OPTIONS_PAYLOAD_FILE ?? "").trim();
  const rawOptions = (rawEnv.OPTIONS_JSON ?? "").trim();
  const payloadObj = payloadPath === "" ? {} : parseJsonOptionObject(readFileSync(payloadPath, "utf8"), "payload-file");
  const optionsObj = rawOptions === "" ? {} : parseJsonOptionObject(rawOptions, "options-json");
  return { ...payloadObj, ...optionsObj };
}

function defaultForSpec(rawEnv, spec) {
  if (spec.defaultEnvVar !== undefined && rawEnv[spec.defaultEnvVar] !== undefined) {
    return rawEnv[spec.defaultEnvVar] ?? "";
  }
  return spec.defaultValue ?? "";
}

function resolveOptionValue(rawEnv, overlay, spec, strict) {
  const effectiveDefault = defaultForSpec(rawEnv, spec);
  const hasOverlay = Object.hasOwn(overlay, spec.key) && overlay[spec.key] !== undefined && overlay[spec.key] !== null;
  if (strict) {
    const dedicated = spec.dedicatedInput ? (rawEnv[spec.envVar] ?? "") : "";
    if (dedicated !== "") {
      return dedicated;
    }
    return hasOverlay ? stringifyOptionValue(overlay[spec.key]) : effectiveDefault;
  }
  const legacy = rawEnv[spec.envVar] ?? "";
  if (legacy !== "" && legacy !== effectiveDefault) {
    return legacy;
  }
  return hasOverlay ? stringifyOptionValue(overlay[spec.key]) : rawEnv[spec.envVar];
}

export function resolveTrustedTriggerEnv(rawEnv) {
  const strict = rawEnv.CHECK_TRUSTED_TRIGGER_STRICT_OPTIONS === "true";
  const overlay = readOptionOverlay(rawEnv);
  const merged = { ...rawEnv };
  if (strict) {
    delete merged.TRUSTED_ACTORS_PATH;
  }
  for (const spec of TRIGGER_OPTION_SPECS) {
    const resolved = resolveOptionValue(rawEnv, overlay, spec, strict);
    if (resolved !== undefined) {
      merged[spec.envVar] = resolved;
    }
  }
  return merged;
}

function parseAppField(env) {
  if (ENV_ID.test(env.APP_FIELD_ID ?? "") && ENV_ID.test(env.APP_FIELD_OPTION ?? "")) {
    return { id: env.APP_FIELD_ID, option: env.APP_FIELD_OPTION };
  }
  return null;
}

function parseAppFieldName(env) {
  const name = (env.APP_FIELD_NAME ?? "").trim();
  const option = (env.APP_FIELD_OPTION_NAME ?? "").trim();
  return name !== "" && option !== "" ? { name, option } : null;
}

function resolveTrustedEnvOrStop(rawEnv) {
  try {
    return resolveTrustedTriggerEnv(rawEnv);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    process.stderr.write(`::warning::check-trusted-trigger: ${message.replaceAll(/[\r\n]/g, " ")}\n`);
    throw new Stop("list-unreadable");
  }
}

function loadListsOrStop(env) {
  try {
    return {
      list: loadTrustedList(trustedListPath(env, env.TRUSTED_ACTORS_PATH)),
      deniedIds: parseDeniedIds(env.DENIED_ACTOR_IDS),
      botSenderIds: parseDeniedIds(env.BOT_SENDER_IDS ?? ""),
    };
  } catch {
    throw new Stop("list-unreadable");
  }
}

function readEventPayload(eventPath) {
  try {
    return JSON.parse(readFileSync(eventPath, "utf8"));
  } catch {
    throw new Stop("no-pr");
  }
}

const envStr = (env, key, fallback = "") => env[key] ?? fallback;
const envTrim = (env, key) => envStr(env, key).trim();

function buildTriggerOptions(env, { event, list, deniedIds, botSenderIds, github, sleep, attemptTimeoutMs }) {
  return {
    eventName: env.EVENT_NAME,
    event,
    repository: env.REPOSITORY,
    list,
    deniedIds,
    triggeringActor: envStr(env, "TRIGGERING_ACTOR"),
    prNumber: env.PR_NUMBER,
    dispatcherRunId: envStr(env, "DISPATCHER_RUN_ID"),
    dispatcherWorkflow: envStr(env, "DISPATCHER_WORKFLOW"),
    runDispatcherWorkflow: envStr(env, "RUN_DISPATCHER_WORKFLOW"),
    runDispatcherUpstreams: envStr(env, "RUN_DISPATCHER_UPSTREAMS").split(/\s+/).filter(Boolean),
    runDispatcherRelay: envStr(env, "RUN_DISPATCHER_RELAY"),
    expectedUpstreamHead: envStr(env, "EXPECTED_UPSTREAM_HEAD"),
    pushedCommit: envStr(env, "PUSHED_COMMIT"),
    lanesAppId: ENV_ID.test(envStr(env, "LANES_APP_ID")) ? Number(env.LANES_APP_ID) : null,
    requirePr: envStr(env, "REQUIRE_PR", "true"),
    requireKind: envStr(env, "REQUIRE_KIND"),
    appLabel: envStr(env, "APP_LABEL"),
    appField: parseAppField(env),
    appFieldName: parseAppFieldName(env),
    appFieldConfig: envTrim(env, "APP_FIELD_CONFIG"),
    botSenderIds,
    trustedWorkflowRunPath: envTrim(env, "TRUSTED_WORKFLOW_RUN_PATH"),
    trustedWorkflowRunJob: envTrim(env, "TRUSTED_WORKFLOW_RUN_JOB"),
    issueAuthor: env.ISSUE_AUTHOR === "true",
    dispatchedWorkflow: envStr(env, "DISPATCHED_WORKFLOW"),
    runId: envStr(env, "GITHUB_RUN_ID"),
    runAttempt: envStr(env, "GITHUB_RUN_ATTEMPT"),
    reconcilerWorkflow: envStr(env, "RECONCILER_WORKFLOW"),
    ciStatusRerunWorkflow: envStr(env, "CI_STATUS_RERUN_WORKFLOW"),
    github: github ?? createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL }),
    sleep,
    attemptTimeoutMs,
  };
}

function stopResultFromError(error, faultReason) {
  const stop = error instanceof Stop;
  if (!stop) {
    console.log(`check-trusted-trigger: unexpected ${error?.name ?? "error"}; stopping`);
  }
  const fault = stop ? error.fault : isFault(error);
  if (faultReason === "true" && fault) {
    return stopped(FAULT_REASON);
  }
  return stopped(stop ? error.reason : "no-pr");
}

export async function main({ env: rawEnv = process.env, github, sleep = defaultSleep, attemptTimeoutMs } = {}) {
  let env = rawEnv;
  let result;
  try {
    env = resolveTrustedEnvOrStop(rawEnv);
    const { list, deniedIds, botSenderIds } = loadListsOrStop(env);
    const event = readEventPayload(env.EVENT_PATH);
    result = await evaluateTrigger(
      buildTriggerOptions(env, { event, list, deniedIds, botSenderIds, github, sleep, attemptTimeoutMs }),
    );
  } catch (error) {
    result = stopResultFromError(error, env.FAULT_REASON);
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
