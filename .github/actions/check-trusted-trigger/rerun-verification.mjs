const HEAD_REF = /^[A-Za-z0-9._/-]+$/;
const SHA = /^[0-9a-f]{40}$/;
const RUN_ID = /^[1-9][0-9]{0,19}$/;
const RUN_ATTEMPT = /^[1-9][0-9]{0,4}$/;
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
const RECONCILER_ATTEMPT_CAP = 3;
const RECONCILER_EVENTS = new Set(["schedule", "workflow_dispatch"]);

const rerunRecordName = (runId, attempt, headSha) => `reconcile-rerun-${runId}-${attempt}-${headSha}`;
const ciStatusRerunRecordName = (runId, attempt, headSha) => `rerun-ci-status-${runId}-${attempt}-${headSha}`;

export const reconcilerRecorder = (workflow) => ({
  workflow,
  attempts: (attempt) => attempt >= RERUN_ATTEMPT && attempt <= RECONCILER_ATTEMPT_CAP,
  name: rerunRecordName,
  started: (run, isListedHuman) => RECONCILER_EVENTS.has(run.event) && (run.event === "schedule" || isListedHuman(run.actor)),
  fromRecord: false,
});

export const ciStatusRerunRecorder = (workflow) => ({
  workflow,
  attempts: (attempt) => attempt >= RERUN_ATTEMPT,
  name: ciStatusRerunRecordName,
  started: (run) => run.event === "workflow_run",
  fromRecord: true,
});

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

const isListed = (ids, user) => Number.isInteger(user?.id) && ids.has(user.id);
const listedHuman = (list, deniedIds) => (user) => isListed(list.humans, user) && !deniedIds.has(user.id);
const timeOf = (value) => (typeof value === "string" ? Date.parse(value) : Number.NaN);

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

async function findRecord({ github, runPath, dispatcherRunId, runId, kind, deps }) {
  const body = await deps.readOrRefuse(github, `${runPath}/artifacts?per_page=100`);
  if (!Array.isArray(body.artifacts)) {
    throw new deps.Stop("untrusted-actor");
  }
  for (const artifact of body.artifacts) {
    if (
      isPlainObject(artifact) &&
      typeof artifact.expired === "boolean" &&
      !artifact.expired &&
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

async function requireRecorded({ github, repository, dispatcherRunId, runId, kind, sleep, deps }) {
  const runPath = `/repos/${repository}/actions/runs/${dispatcherRunId}`;
  for (let sleeps = 0; ; sleeps += 1) {
    const { status } = await deps.readOrRefuse(github, runPath);
    const found = await findRecord({ github, runPath, dispatcherRunId, runId, kind, deps });
    if (found !== null) {
      return found;
    }
    if (sleeps === RECORD_MAX_SLEEPS) {
      throw new deps.Stop("untrusted-actor");
    }
    console.log(
      `check-trusted-trigger: dispatcher record: absent, re-read ${sleeps + 1} (dispatcher run ${dispatcherRunId}, run ${runId})`,
    );
    await sleep(RECORD_WAIT_MS);
    if (status === "completed") {
      const late = await findRecord({ github, runPath, dispatcherRunId, runId, kind, deps });
      if (late !== null) {
        return late;
      }
      throw new deps.Stop("untrusted-actor");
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

function upstreamHeadHolds({ upstreamSha, pullSha, expectedUpstreamHead, pushedCommit }) {
  if (expectedUpstreamHead === "") {
    return upstreamSha === pullSha;
  }
  return upstreamSha === expectedUpstreamHead && (pullSha === expectedUpstreamHead || (pushedCommit !== "" && pullSha === pushedCommit));
}

async function dispatchJobStart({ github, repository, dispatcherRunId, attempt, deps }) {
  const body = await deps.readOrRefuse(github, `/repos/${repository}/actions/runs/${dispatcherRunId}/jobs?per_page=100`);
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
    throw new deps.Stop("untrusted-actor");
  }
  return timeOf(jobs[0].started_at);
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
  deps,
}) {
  const upstream = await deps.readOrRefuse(github, `/repos/${repository}/actions/runs/${found}`);
  const relayed = runDispatcherRelay !== "" && upstream.path === runDispatcherRelay;
  const reconciler = reconcilerRecorder(reconcilerWorkflow);
  const recordedRerun =
    !relayed &&
    reconcilerWorkflow !== "" &&
    upstream.triggering_actor?.id === deps.ACTIONS_BOT_ID &&
    Number.isInteger(upstream.run_attempt) &&
    reconciler.attempts(upstream.run_attempt);
  const reviewed =
    String(upstream.id) === found &&
    upstreamStartedBy({ upstream, pullNumber: pull.number, runDispatcherUpstreams, relayed, recordedRerun, isListedHuman, vouches }) &&
    upstream.repository?.full_name === repository &&
    upstream.head_repository?.full_name === repository &&
    upstreamHeadHolds({ upstreamSha: upstream.head_sha, pullSha: pull.head.sha, expectedUpstreamHead, pushedCommit });
  if (!reviewed) {
    throw new deps.Stop("untrusted-actor");
  }
  if (recordedRerun) {
    await verifyRecordedRerun(
      {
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
      },
      deps,
    );
  }
}

export async function verifyDispatcher(
  {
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
  },
  deps,
) {
  const defaultBranch = event.repository?.default_branch;
  if (!hasValidDispatcherInputs({ dispatcherRunId, runId, dispatchedWorkflow, defaultBranch, eventRef: event.ref })) {
    throw new deps.Stop("untrusted-actor");
  }
  const isListedHuman = listedHuman(list, deniedIds);
  const dispatcher = await deps.readOrRefuse(github, `/repos/${repository}/actions/runs/${dispatcherRunId}`);
  const own = await deps.readOrRefuse(github, `/repos/${repository}/actions/runs/${runId}`);
  const viaRun = dispatcher.event === "workflow_run";
  const viaTarget = dispatcher.event === TARGET_EVENT;
  const windowStart = viaRun
    ? await dispatchJobStart({ github, repository, dispatcherRunId, attempt: dispatcher.run_attempt, deps })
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
    throw new deps.Stop("untrusted-actor");
  }
  if (!viaTarget) {
    await deps.requireOnDefaultBranch(github, repository, defaultBranch, dispatcher.head_sha, "untrusted-actor");
  }
  if (hasInvalidExpectedHead({ viaRun, expectedUpstreamHead, pushedCommit })) {
    throw new deps.Stop("untrusted-actor");
  }
  const kind = dispatcherKind(viaRun, viaTarget);
  const found = await requireRecorded({ github, repository, dispatcherRunId, runId, kind, sleep, deps });
  if (viaTarget) {
    await deps.requireOnDefaultBranch(github, repository, defaultBranch, found, "untrusted-actor");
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
      deps,
    });
  }
  return own;
}

export function checkDispatchedRerunner({ ids }, deniedIds, own, deps) {
  const rerunner = own.triggering_actor;
  const trusted =
    Number.isInteger(rerunner?.id) &&
    !deniedIds.has(rerunner.id) &&
    ((rerunner.id === deps.ACTIONS_BOT_ID && own.run_attempt === 1) || ids.has(rerunner.id));
  if (!trusted) {
    throw new deps.Stop("untrusted-rerunner");
  }
}

function isValidRecordedRerunAttempt({ own, runId, attempt, repository, ownStarted, actionsBotId }) {
  return (
    String(own.id) === runId &&
    own.run_attempt === attempt &&
    own.triggering_actor?.id === actionsBotId &&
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
    typeof artifact.expired === "boolean" &&
    !artifact.expired &&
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
  deps,
}) {
  if (run.run_attempt === 1 || isListedHuman(run.triggering_actor)) {
    return true;
  }
  return reconcilerRecordVouches(
    {
      github,
      repository,
      defaultBranch,
      list,
      deniedIds,
      reconcilerWorkflow,
      runId: run.id,
      runAttempt: run.run_attempt,
      sleep,
    },
    deps,
  );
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
  deps,
}) {
  if (!isCandidateRerunArtifact(artifact, name, ownStarted)) {
    return "continue";
  }
  const count = candidates.get(name) ?? 0;
  if (count >= RECORD_MAX_CANDIDATES) {
    console.log(`check-trusted-trigger: re-run record ${name}: over ${RECORD_MAX_CANDIDATES} candidate runs (run ${runId})`);
    return "stop";
  }
  candidates.set(name, count + 1);
  let run;
  try {
    run = await deps.readOrRefuse(github, `/repos/${repository}/actions/runs/${artifact.workflow_run.id}`, refuse);
  } catch {
    return "continue";
  }
  const recorded = timeOf(artifact.created_at);
  if (!isTrustedRecordingRun({ run, artifact, recorder, repository, defaultBranch, ownStarted, recorded, isListedHuman })) {
    return "continue";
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
    deps,
  });
  if (!rerunTrusted) {
    return "continue";
  }
  await deps.requireOnDefaultBranch(github, repository, defaultBranch, run.head_sha, refuse);
  return "matched";
}

async function searchArtifactPage(artifacts, recorder, name, checkArtifact) {
  for (const artifact of artifacts) {
    const verdict = await checkArtifact(artifact, recorder, name);
    if (verdict !== "continue") {
      return verdict;
    }
  }
  return "continue";
}

async function searchRecorderArtifacts({ readListing, listingPath, recorder, name, checkArtifact, isLastRecorder, refuse, Stop }) {
  for (let page = 1; page <= RECORD_MAX_PAGES; page += 1) {
    const body = await readListing(`${listingPath}&page=${page}`);
    if (!Array.isArray(body.artifacts)) {
      throw new Stop(refuse);
    }
    const verdict = await searchArtifactPage(body.artifacts, recorder, name, checkArtifact);
    if (verdict === "matched") {
      return true;
    }
    if (verdict === "stop") {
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

export async function verifyRecordedRerun(
  { github, repository, event, list, deniedIds, recorders, runId, runAttempt, sleep, reconcilerWorkflow = "", refuse = "untrusted-rerunner" },
  deps,
) {
  const defaultBranch = event.repository?.default_branch;
  const attempt = Number(runAttempt);
  const usable = RUN_ATTEMPT.test(runAttempt) ? recorders.filter((recorder) => recorder.workflow !== "" && recorder.attempts(attempt)) : [];
  if (
    deniedIds.has(deps.ACTIONS_BOT_ID) ||
    !RUN_ID.test(runId) ||
    usable.length === 0 ||
    typeof defaultBranch !== "string" ||
    !HEAD_REF.test(defaultBranch)
  ) {
    throw new deps.Stop(refuse);
  }
  const own = await deps.readOrRefuse(github, `/repos/${repository}/actions/runs/${runId}/attempts/${attempt}`, refuse);
  const ownStarted = timeOf(own.run_started_at);
  if (!isValidRecordedRerunAttempt({ own, runId, attempt, repository, ownStarted, actionsBotId: deps.ACTIONS_BOT_ID })) {
    throw new deps.Stop(refuse);
  }
  const isListedHuman = listedHuman(list, deniedIds);
  const readListing = (apiPath) => deps.readOrRefuse(github, apiPath, refuse);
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
      deps,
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
        Stop: deps.Stop,
      });
      if (found) {
        return;
      }
    }
  }
  throw new deps.Stop(refuse);
}

export async function reconcilerRecordVouches(
  { github, repository, defaultBranch, list, deniedIds, reconcilerWorkflow, runId, runAttempt = RERUN_ATTEMPT, sleep },
  deps,
) {
  if (reconcilerWorkflow === "") {
    return false;
  }
  try {
    await verifyRecordedRerun(
      {
        github,
        repository,
        event: { repository: { default_branch: defaultBranch } },
        list,
        deniedIds,
        recorders: [reconcilerRecorder(reconcilerWorkflow)],
        runId: String(runId),
        runAttempt: String(runAttempt),
        sleep: sleep ?? deps.defaultSleep,
      },
      deps,
    );
    return true;
  } catch (error) {
    if (error instanceof deps.Stop) {
      return false;
    }
    throw error;
  }
}
