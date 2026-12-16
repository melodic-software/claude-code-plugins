import assert from "node:assert/strict";
import { test } from "node:test";

import { evaluateMergeTrigger } from "./check-merge-trigger.mjs";

const REPO = "melodic-software/claude-code-plugins";
const REPO_ID = "1277265216"; // magic-id: allow synthetic fixture repository ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const DEPENDABOT_ID = 49699333; // magic-id: allow GitHub platform dependabot[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const RELEASE_BOT_ID = 337859524; // magic-id: allow melodic-release[bot] user ID (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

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
  const basePr = {
    draft: false,
    labels: [],
    head: { ref: "dependabot/npm_and_yarn/foo", repo: { full_name: REPO, id: Number(REPO_ID) } },
    user: { id: DEPENDABOT_ID, login: "dependabot[bot]" },
  };
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: { action: "opened", sender: { id: DEPENDABOT_ID }, pull_request: basePr },
    }),
    { proceed: "true", "download-standards": "true" },
  );
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        action: "opened",
        sender: { id: RELEASE_BOT_ID },
        pull_request: {
          ...basePr,
          head: { ref: "release/v1.2.3", repo: { full_name: REPO, id: Number(REPO_ID) } },
          user: { id: RELEASE_BOT_ID, login: "melodic-release[bot]" },
        },
      },
    }),
    { proceed: "true", "download-standards": "true" },
  );
  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        action: "opened",
        sender: { id: DEPENDABOT_ID },
        pull_request: { ...basePr, labels: [{ name: "do-not-merge" }] },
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
        workflow_run: {
          name: "PR Require Checks",
          path: ".github/workflows/pr-require-checks.yml",
          event: "pull_request",
          conclusion: "success",
          head_branch: "dependabot/pip/ruff",
          repository: { full_name: REPO },
          head_repository: { full_name: REPO },
        },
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
        workflow_run: {
          name: "PR Require Checks",
          path: ".github/workflows/pr-require-checks.yml",
          event: "pull_request",
          conclusion: "success",
          head_branch: "feat/regular-pr",
          repository: { full_name: REPO },
          head_repository: { full_name: REPO },
        },
      },
    }),
    { proceed: "false", "download-standards": "false" },
  );
});
