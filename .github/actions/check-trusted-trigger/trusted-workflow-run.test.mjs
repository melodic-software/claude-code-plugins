import assert from "node:assert/strict";
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { GitHubError } from "../../scripts/lib/github-client.mjs";
import { readOutputs } from "../check-kill-switch/fixtures/read-outputs.mjs";
import { main } from "./check-trusted-trigger.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const FIXTURES = path.join(HERE, "fixtures");
const REPOSITORY = "melodic-software/claude-code-plugins";
const LIST = path.join(FIXTURES, "trusted-actors.json");
const OWN_RUN_ID = "39000000001";
const USERS = {
  "kyle-sexton": { login: "kyle-sexton", id: 153232337, type: "User" },
  stranger: { login: "stranger", id: 9999001, type: "User" },
  "melodic-automation-lanes[bot]": { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" },
  "github-actions[bot]": { login: "github-actions[bot]", id: 41898282, type: "Bot" },
};
const STOPPED = (reason) => ({
  proceed: "false",
  reason,
  "pr-number": "",
  "head-ref": "",
  "head-sha": "",
  "base-sha": "",
  "pr-base-sha": "",
});
const PROCEED_ACTOR = {
  proceed: "true",
  reason: "ok",
  "pr-number": "",
  "head-ref": "",
  "head-sha": "",
  "base-sha": "",
  "pr-base-sha": "",
};

const fixture = (name) => JSON.parse(readFileSync(path.join(FIXTURES, name), "utf8"));

function fakeGitHub(routes) {
  const github = async (method, apiPath) => {
    const key = `${method} ${apiPath}`;
    if (!(key in routes)) {
      throw new GitHubError(404, key);
    }
    const value = typeof routes[key] === "function" ? routes[key]() : routes[key];
    if (value instanceof GitHubError) {
      throw value;
    }
    return structuredClone(value);
  };
  github.routes = routes;
  return github;
}

let dir;
beforeEach(() => {
  dir = tempDir("trusted-workflow-run-");
});
afterEach(() => {
  rmSync(dir, { recursive: true, force: true });
});

function writeJson(name, value) {
  const file = path.join(dir, name);
  writeFileSync(file, typeof value === "string" ? value : JSON.stringify(value));
  return file;
}

async function runGate({
  event,
  github,
  deniedActorIds = "",
  triggeringActor = "kyle-sexton",
  lanesAppId,
  trustedWorkflowRunPath,
  trustedWorkflowRunJob,
  runAttempt = "1",
}) {
  const outputPath = writeJson("output", "");
  const ownRoute = `GET /repos/${REPOSITORY}/actions/runs/${OWN_RUN_ID}`;
  const record = { id: Number(OWN_RUN_ID), run_attempt: Number(runAttempt), triggering_actor: USERS[triggeringActor.toLowerCase()] };
  const withOwnRun = async (method, apiPath, ...rest) => {
    const key = `${method} ${apiPath}`;
    if (key !== ownRoute || key in (github.routes ?? {})) {
      return github(method, apiPath, ...rest);
    }
    return structuredClone(record);
  };
  await main({
    env: {
      EVENT_NAME: "workflow_run",
      EVENT_PATH: writeJson("event.json", event),
      TRUSTED_ACTORS_PATH: LIST,
      DENIED_ACTOR_IDS: deniedActorIds,
      TRIGGERING_ACTOR: triggeringActor,
      REPOSITORY,
      GITHUB_OUTPUT: outputPath,
      REQUIRE_PR: "false",
      REQUIRE_KIND: "human",
      GITHUB_RUN_ID: OWN_RUN_ID,
      GITHUB_RUN_ATTEMPT: runAttempt,
      ...(lanesAppId === undefined ? {} : { LANES_APP_ID: lanesAppId }),
      ...(trustedWorkflowRunPath === undefined ? {} : { TRUSTED_WORKFLOW_RUN_PATH: trustedWorkflowRunPath }),
      ...(trustedWorkflowRunJob === undefined ? {} : { TRUSTED_WORKFLOW_RUN_JOB: trustedWorkflowRunJob }),
    },
    github: withOwnRun,
    sleep: async () => {},
  });
  return readOutputs(readFileSync(outputPath, "utf8"));
}

test("trusted-workflow-run-path: admits verified default-branch workflow_run with require-pr false and rejects tampered or untrusted runs", async () => {
  const CAPTURED_RUN = fixture("api-run-pr-merge.json");
  const MERGE_PATH = CAPTURED_RUN.path;
  const UPSTREAM_ID = CAPTURED_RUN.id;
  const MAIN_SHA = CAPTURED_RUN.head_sha;
  const upstreamRun = (overrides = {}) => ({
    ...structuredClone(CAPTURED_RUN),
    ...overrides,
  });
  const wfEvent = (overrides = {}) => ({
    repository: { default_branch: "main", full_name: REPOSITORY },
    sender: USERS["melodic-automation-lanes[bot]"],
    workflow_run: upstreamRun(overrides),
  });
  const routes = (overrides = {}) =>
    fakeGitHub({
      [`GET /repos/${REPOSITORY}/actions/runs/${UPSTREAM_ID}`]: upstreamRun(),
      [`GET /repos/${REPOSITORY}/git/ref/heads/main`]: { ref: "refs/heads/main", object: { sha: MAIN_SHA, type: "commit" } },
      [`GET /repos/${REPOSITORY}/compare/${MAIN_SHA}...${MAIN_SHA}`]: { status: "identical" },
      ...overrides,
    });

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      lanesAppId: String(USERS["melodic-automation-lanes[bot]"].id),
      trustedWorkflowRunPath: MERGE_PATH,
      triggeringActor: "melodic-automation-lanes[bot]",
      github: routes(),
    }),
    PROCEED_ACTOR,
    "attempt 1 from lanes App succeeds",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      lanesAppId: String(USERS["melodic-automation-lanes[bot]"].id),
      trustedWorkflowRunPath: MERGE_PATH,
      triggeringActor: "github-actions[bot]",
      github: routes(),
    }),
    PROCEED_ACTOR,
    "attempt 1 from github-actions[bot] succeeds",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: "",
      github: routes(),
    }),
    STOPPED("no-pr"),
    "empty trusted-workflow-run-path keeps require-pr false workflow_run closed",
  );

  for (const [label, override] of [
    ["wrong path", { path: ".github/workflows/other.yml" }],
    ["non-success conclusion", { conclusion: "skipped" }],
    ["non-default head_branch", { head_branch: "feat/fork" }],
    ["fork head_repository", { head_repository: { full_name: "stranger/claude-code-plugins" } }],
  ]) {
    assert.deepEqual(
      await runGate({
        event: wfEvent(override),
        trustedWorkflowRunPath: MERGE_PATH,
        github: routes(),
      }),
      STOPPED("untrusted-actor"),
      label,
    );
  }

  for (const [label, apiOverride] of [
    ["mismatched upstream API head_sha", { head_sha: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" }],
    ["mismatched upstream API conclusion", { conclusion: "failure" }],
    ["mismatched upstream API path", { path: ".github/workflows/other.yml" }],
  ]) {
    assert.deepEqual(
      await runGate({
        event: wfEvent(),
        trustedWorkflowRunPath: MERGE_PATH,
        github: routes({ [`GET /repos/${REPOSITORY}/actions/runs/${UPSTREAM_ID}`]: upstreamRun(apiOverride) }),
      }),
      STOPPED("untrusted-actor"),
      label,
    );
  }

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      github: routes({ [`GET /repos/${REPOSITORY}/compare/${MAIN_SHA}...${MAIN_SHA}`]: { status: "diverged" } }),
    }),
    STOPPED("untrusted-actor"),
    "head_sha not on default branch is rejected",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      triggeringActor: "stranger",
      github: routes(),
    }),
    STOPPED("untrusted-rerunner"),
    "untrusted actor on attempt 1 is rejected",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      deniedActorIds: String(USERS["kyle-sexton"].id),
      trustedWorkflowRunPath: MERGE_PATH,
      triggeringActor: "kyle-sexton",
      github: routes(),
    }),
    STOPPED("untrusted-rerunner"),
    "denied rerunner id is rejected",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      runAttempt: "2",
      triggeringActor: "github-actions[bot]",
      github: routes(),
    }),
    STOPPED("untrusted-rerunner"),
    "attempt 2 by github-actions[bot] is rejected",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      runAttempt: "2",
      triggeringActor: "kyle-sexton",
      github: routes(),
    }),
    PROCEED_ACTOR,
    "attempt 2 by listed human succeeds",
  );
});

test("trusted-workflow-run-job: proceeds only when the named upstream job or reusable job completed with success", async () => {
  const CAPTURED_RUN = fixture("api-run-pr-merge.json");
  const CAPTURED_JOBS = fixture("api-run-pr-merge-jobs.json");
  const MERGE_PATH = CAPTURED_RUN.path;
  const UPSTREAM_ID = CAPTURED_RUN.id;
  const MAIN_SHA = CAPTURED_RUN.head_sha;
  const upstreamRun = (overrides = {}) => ({
    ...structuredClone(CAPTURED_RUN),
    ...overrides,
  });
  const capturedJobs = (mutate = () => {}, attempt = 1) => {
    const payload = structuredClone(CAPTURED_JOBS);
    for (const job of payload.jobs) {
      job.run_id = UPSTREAM_ID;
      job.run_attempt = attempt;
      job.head_sha = MAIN_SHA;
    }
    mutate(payload);
    payload.total_count = payload.jobs.length;
    return payload;
  };
  const wfEvent = (overrides = {}) => ({
    repository: { default_branch: "main", full_name: REPOSITORY },
    sender: USERS["melodic-automation-lanes[bot]"],
    workflow_run: upstreamRun(overrides),
  });
  const routes = ({ attempt = 1, runOverrides = {}, jobsPayload = capturedJobs(() => {}, attempt), jobsError } = {}) =>
    fakeGitHub({
      [`GET /repos/${REPOSITORY}/actions/runs/${UPSTREAM_ID}`]: upstreamRun({ run_attempt: attempt, ...runOverrides }),
      [`GET /repos/${REPOSITORY}/actions/runs/${UPSTREAM_ID}/attempts/${attempt}/jobs?per_page=100`]:
        jobsError ?? jobsPayload,
      [`GET /repos/${REPOSITORY}/git/ref/heads/main`]: { ref: "refs/heads/main", object: { sha: MAIN_SHA, type: "commit" } },
      [`GET /repos/${REPOSITORY}/compare/${MAIN_SHA}...${MAIN_SHA}`]: { status: "identical" },
    });

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      lanesAppId: String(USERS["melodic-automation-lanes[bot]"].id),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes(),
    }),
    PROCEED_ACTOR,
    "captured reusable job Merge / Reconcile Merge succeeding proceeds",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({
        jobsPayload: capturedJobs((payload) => {
          payload.jobs[1].name = "Merge";
        }),
      }),
    }),
    PROCEED_ACTOR,
    "direct Merge job succeeding proceeds",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({
        jobsPayload: capturedJobs((payload) => {
          payload.jobs[1].name = "Merge";
          payload.jobs[1].conclusion = "skipped";
        }),
      }),
    }),
    STOPPED("upstream-job-skipped"),
    "skipped Merge job stops Automation Work wakeup",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({
        jobsPayload: capturedJobs((payload) => {
          payload.jobs = payload.jobs.slice(0, 1);
        }),
      }),
    }),
    STOPPED("upstream-job-skipped"),
    "absent Merge job stops fail-closed",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({
        jobsPayload: capturedJobs((payload) => {
          const failedSibling = structuredClone(payload.jobs[1]);
          failedSibling.name = "Merge / Extra";
          failedSibling.conclusion = "failure";
          payload.jobs.push(failedSibling);
        }),
      }),
    }),
    STOPPED("upstream-job-skipped"),
    "any failing job under Merge prefix stops fail-closed",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent({ run_attempt: 2 }),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({ attempt: 2 }),
    }),
    PROCEED_ACTOR,
    "upstream attempt 2 checks /attempts/2/jobs",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent({ run_attempt: 0 }),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes(),
    }),
    STOPPED("untrusted-actor"),
    "invalid event run_attempt stops fail-closed",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent({ run_attempt: 1 }),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({ attempt: 2 }),
    }),
    STOPPED("untrusted-actor"),
    "mismatched upstream run_attempt stops fail-closed",
  );

  assert.deepEqual(
    await runGate({
      event: wfEvent(),
      trustedWorkflowRunPath: MERGE_PATH,
      trustedWorkflowRunJob: "Merge",
      triggeringActor: "github-actions[bot]",
      github: routes({ jobsError: new GitHubError(500, "boom") }),
    }),
    STOPPED("untrusted-actor"),
    "jobs API error stops fail-closed",
  );
});
