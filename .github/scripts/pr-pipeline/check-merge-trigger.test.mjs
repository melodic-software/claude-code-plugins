import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { evaluateMergeTrigger } from "./check-merge-trigger.mjs";

const CAPTURED_PR = JSON.parse(
  readFileSync(new URL("./fixtures/pull-request-sample.json", import.meta.url), "utf8"),
);
const CAPTURED_RUN = JSON.parse(
  readFileSync(new URL("./fixtures/workflow-run-sample.json", import.meta.url), "utf8"),
);

const REPO = CAPTURED_PR.head.repo.full_name;
const REPO_ID = String(CAPTURED_PR.head.repo.id);
const DEPENDABOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const RELEASE_BOT_ID = 337859524; // magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

function prWith({ ref, userId, login, labels = [], draft = false }) {
  const pr = structuredClone(CAPTURED_PR);
  pr.draft = draft;
  pr.labels = labels;
  pr.head.ref = ref;
  pr.user.id = userId;
  pr.user.login = login;
  return pr;
}

function workflowRunWith(overrides) {
  return {
    ...structuredClone(CAPTURED_RUN),
    ...overrides,
  };
}

test("workflow_dispatch runs only on main and downloads standards", () => {
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_dispatch",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {},
    }),
    { proceed: "true", "download-standards": "true" },
  );
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_dispatch",
      ref: "refs/heads/feat/x",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {},
    }),
    { proceed: "false", "download-standards": "false" },
  );
});

test("pull_request_target admits same-repo non-draft Dependabot and release PRs without do-not-merge", () => {
  const dependabotPr = prWith({
    ref: "dependabot/npm_and_yarn/foo",
    userId: DEPENDABOT_ID,
    login: "dependabot[bot]",
  });
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: { action: "opened", sender: { ...CAPTURED_PR.user, id: DEPENDABOT_ID, login: "dependabot[bot]" }, pull_request: dependabotPr },
    }),
    { proceed: "true", "download-standards": "true" },
  );

  const releasePr = prWith({
    ref: "release/v1.2.3",
    userId: RELEASE_BOT_ID,
    login: "melodic-release[bot]",
  });
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        action: "opened",
        sender: { ...CAPTURED_PR.user, id: RELEASE_BOT_ID, login: "melodic-release[bot]" },
        pull_request: releasePr,
      },
    }),
    { proceed: "true", "download-standards": "true" },
  );

  const heldPr = prWith({
    ref: "dependabot/npm_and_yarn/foo",
    userId: DEPENDABOT_ID,
    login: "dependabot[bot]",
    labels: [{ name: "do-not-merge" }],
  });
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        action: "opened",
        sender: { ...CAPTURED_PR.user, id: DEPENDABOT_ID, login: "dependabot[bot]" },
        pull_request: heldPr,
      },
    }),
    { proceed: "false", "download-standards": "false" },
  );
});

test("workflow_run filters PR Require Checks and sets download-standards for Dependabot/checks success", () => {
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_run",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        workflow_run: workflowRunWith({
          name: "PR Require Checks",
          path: ".github/workflows/pr-require-checks.yml",
          event: "pull_request",
          conclusion: "success",
          head_branch: "dependabot/pip/ruff",
        }),
      },
    }),
    { proceed: "true", "download-standards": "true" },
  );
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_run",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        workflow_run: workflowRunWith({
          name: "PR Require Checks",
          path: ".github/workflows/pr-require-checks.yml",
          event: "pull_request",
          conclusion: "success",
          head_branch: "feat/regular-pr",
        }),
      },
    }),
    { proceed: "false", "download-standards": "false" },
  );
});
