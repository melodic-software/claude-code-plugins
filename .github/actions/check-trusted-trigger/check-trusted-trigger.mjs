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
export const RECONCILER_ATTEMPT_CAP = 3;

export const rerunRecordName = (runId, attempt, headSha) => `reconcile-rerun-${runId}-${attempt}-${headSha}`;

export const ciStatusRerunRecordName = (runId, attempt, headSha) => `rerun-ci-status-${runId}-${attempt}-${headSha}`;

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

const rerunDeps = { Stop, readOrRefuse, requireOnDefaultBranch, defaultSleep, ACTIONS_BOT_ID };

export async function reconcilerRecordVouches(options) {
  const { reconcilerRecordVouches: checkVouches } = await import("./rerun-verification.mjs");
  return checkVouches(options, rerunDeps);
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
  const { ciStatusRerunRecorder, reconcilerRecorder, verifyRecordedRerun } = await import("./rerun-verification.mjs");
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
    await verifyRecordedRerun(
      {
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
      },
      rerunDeps,
    );
  }
  if (reconcilerWorkflow !== "" && String(triggeringActor).toLowerCase() === "github-actions[bot]") {
    const reconciler = [reconcilerRecorder(reconcilerWorkflow)];
    await verifyRecordedRerun(
      { github, repository, event, list, deniedIds, recorders: reconciler, runId, runAttempt, sleep, reconcilerWorkflow },
      rerunDeps,
    );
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
    const { checkDispatchedRerunner, verifyDispatcher } = await import("./rerun-verification.mjs");
    const own = await verifyDispatcher(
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
        runDispatcherRelay,
        expectedUpstreamHead,
        pushedCommit,
        lanesAppId,
        dispatchedWorkflow,
        reconcilerWorkflow,
        runId,
        sleep,
      },
      rerunDeps,
    );
    checkDispatchedRerunner(list, deniedIds, own, rerunDeps);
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

async function resolveTrustedEnvOrStop(rawEnv) {
  try {
    const { resolveTrustedTriggerEnv } = await import("./options.mjs");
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
    env = await resolveTrustedEnvOrStop(rawEnv);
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
