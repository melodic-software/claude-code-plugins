import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { evaluateDemotionTrigger } from "./resolve-trigger.mjs";

const CAPTURED_RUN = JSON.parse(
  readFileSync(new URL("./fixtures/workflow-run-sample.json", import.meta.url), "utf8"),
);
const REPO = CAPTURED_RUN.repository.full_name;

function workflowRunWith(overrides) {
  return {
    ...structuredClone(CAPTURED_RUN),
    ...overrides,
  };
}

const dispatch = (over) =>
  evaluateDemotionTrigger({
    eventName: "workflow_dispatch",
    ref: "refs/heads/main",
    repository: REPO,
    closeCleared: "",
    workflowRun: null,
    ...over,
  });

const completed = (runOver) =>
  dispatch({
    eventName: "workflow_run",
    workflowRun: workflowRunWith({
      name: "PR Require Checks",
      event: "schedule",
      head_branch: "main",
      conclusion: "failure",
      run_attempt: 1,
      ...runOver,
    }),
  });

test("workflow_dispatch on main routes to demotion or close-cleared", () => {
  const demote = dispatch();
  assert.equal(demote.verify, "true");
  assert.equal(demote["run-demotion"], "true");
  assert.equal(demote["run-close-cleared"], "false");

  const close = dispatch({ closeCleared: "true" });
  assert.equal(close.verify, "true");
  assert.equal(close["run-demotion"], "false");
  assert.equal(close["run-close-cleared"], "true");

  const offMain = dispatch({ ref: "refs/heads/feat/x" });
  assert.equal(offMain["run-demotion"], "false");
  assert.equal(offMain["run-close-cleared"], "false");
});

test("workflow_run admits red PR Require Checks schedule/dispatch and attempt >= 2 recovery", () => {
  const red = completed();
  assert.equal(red.verify, "true");
  assert.equal(red["run-demotion"], "true");
  assert.equal(red["run-close-cleared"], "false");
  assert.equal(red["trusted-path"], ".github/workflows/pr-require-checks.yml");

  const greenAttempt1 = completed({ conclusion: "success" });
  assert.equal(greenAttempt1.verify, "false");
  assert.equal(greenAttempt1["run-demotion"], "false");
  assert.equal(greenAttempt1["run-close-cleared"], "false");

  const greenAttempt2 = completed({
    event: "workflow_dispatch",
    conclusion: "success",
    run_attempt: 2,
  });
  assert.equal(greenAttempt2["run-demotion"], "true");
  assert.equal(greenAttempt2["run-close-cleared"], "false");
});

test("workflow_run admits Post Merge Detect Silent Revert push and rejects forks or PR events", () => {
  const canary = completed({
    name: "Post Merge Detect Silent Revert",
    event: "push",
    conclusion: "success",
  });
  assert.equal(canary.verify, "true");
  assert.equal(canary["run-demotion"], "true");
  assert.equal(canary["run-close-cleared"], "false");
  assert.equal(canary["trusted-path"], ".github/workflows/post-merge-detect-silent-revert.yml");
  assert.equal(canary["trusted-events"], "push");

  const fork = completed({
    head_repository: { ...CAPTURED_RUN.head_repository, full_name: "attacker/claude-code-plugins" },
  });
  assert.equal(fork.verify, "false");
  assert.equal(fork["run-demotion"], "false");
});
