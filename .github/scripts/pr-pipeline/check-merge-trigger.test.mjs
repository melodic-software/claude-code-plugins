import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { evaluateMergeTrigger, loadSelfMergingAppIds } from "./check-merge-trigger.mjs";

function findRepoRoot(startUrl) {
  let dir = dirname(fileURLToPath(startUrl));
  while (true) {
    if (
      existsSync(join(dir, "docs", "conventions", "pr-pipeline.yaml")) ||
      existsSync(join(dir, ".git"))
    ) {
      return dir;
    }
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const PIPELINE_YAML_PATH = join(
  findRepoRoot(import.meta.url),
  "docs",
  "conventions",
  "pr-pipeline.yaml",
);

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

test("pull_request_target admits same-repo non-draft Dependabot PRs without do-not-merge and excludes self-merging release apps", () => {
  const selfMergingAppIds = loadSelfMergingAppIds(PIPELINE_YAML_PATH);
  assert.equal(selfMergingAppIds.has(RELEASE_BOT_ID), true);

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
      event: {
        action: "opened",
        sender: { ...CAPTURED_PR.user, id: DEPENDABOT_ID, login: "dependabot[bot]" },
        pull_request: dependabotPr,
      },
      selfMergingAppIds,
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
        sender: { ...CAPTURED_PR.user, id: DEPENDABOT_ID, login: "dependabot[bot]" },
        pull_request: dependabotPr,
      },
      selfMergingAppIds: new Set([DEPENDABOT_ID]),
    }),
    { proceed: "false", "download-standards": "false" },
  );

  const releasePr = prWith({
    ref: "release/plugins",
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
      selfMergingAppIds,
    }),
    { proceed: "false", "download-standards": "false" },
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

test("pull_request_target rejects drafts, forks, non-hold unlabels, non-release bot branches, and sender mismatches", () => {
  const dependabotSender = { ...CAPTURED_PR.user, id: DEPENDABOT_ID, login: "dependabot[bot]" };
  const releaseSender = { ...CAPTURED_PR.user, id: RELEASE_BOT_ID, login: "melodic-release[bot]" };

  const forkPr = prWith({
    ref: "dependabot/pip/ruff",
    userId: DEPENDABOT_ID,
    login: "dependabot[bot]",
  });
  forkPr.head.repo.full_name = "outsider/claude-code-plugins";
  forkPr.head.repo.id = 999999999;

  const wrongIdPr = prWith({
    ref: "dependabot/pip/ruff",
    userId: DEPENDABOT_ID,
    login: "dependabot[bot]",
  });
  wrongIdPr.head.repo.id = 999999999;

  const cases = [
    [
      "draft PR",
      {
        action: "opened",
        sender: dependabotSender,
        pull_request: prWith({
          ref: "dependabot/pip/ruff",
          userId: DEPENDABOT_ID,
          login: "dependabot[bot]",
          draft: true,
        }),
      },
    ],
    [
      "fork full_name mismatch",
      { action: "opened", sender: dependabotSender, pull_request: forkPr },
    ],
    [
      "fork repo id mismatch",
      { action: "opened", sender: dependabotSender, pull_request: wrongIdPr },
    ],
    [
      "unlabeled non-hold label",
      {
        action: "unlabeled",
        label: { name: "documentation" },
        sender: dependabotSender,
        pull_request: prWith({
          ref: "dependabot/pip/ruff",
          userId: DEPENDABOT_ID,
          login: "dependabot[bot]",
        }),
      },
    ],
    [
      "release bot on non-release branch",
      {
        action: "opened",
        sender: releaseSender,
        pull_request: prWith({
          ref: "feat/not-release",
          userId: RELEASE_BOT_ID,
          login: "melodic-release[bot]",
        }),
      },
    ],
    [
      "sender/author ID mismatch",
      {
        action: "opened",
        sender: { ...CAPTURED_PR.user, id: 12345, login: "other-user" },
        pull_request: prWith({
          ref: "dependabot/pip/ruff",
          userId: DEPENDABOT_ID,
          login: "dependabot[bot]",
        }),
      },
    ],
    [
      "non-bot human author",
      {
        action: "opened",
        sender: { ...CAPTURED_PR.user, id: 12345, login: "kyle-sexton" },
        pull_request: prWith({ ref: "feat/human", userId: 12345, login: "kyle-sexton" }),
      },
    ],
  ];

  for (const [name, event] of cases) {
    assert.deepEqual(
      evaluateMergeTrigger({
        eventName: "pull_request_target",
        ref: "refs/heads/main",
        repository: REPO,
        repositoryId: REPO_ID,
        event,
      }),
      { proceed: "false", "download-standards": "false" },
      name,
    );
  }

  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "pull_request_target",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        action: "unlabeled",
        label: { name: "do-not-merge" },
        sender: dependabotSender,
        pull_request: prWith({
          ref: "dependabot/pip/ruff",
          userId: DEPENDABOT_ID,
          login: "dependabot[bot]",
        }),
      },
    }),
    { proceed: "true", "download-standards": "true" },
    "unlabeling do-not-merge on a Dependabot PR by Dependabot proceeds",
  );
});

test("workflow_run handles ignored conclusions, disallowed events, PR Require Checks failure, and On Pull Request Review paths", () => {
  for (const conclusion of ["skipped", "cancelled", "neutral"]) {
    assert.deepEqual(
      evaluateMergeTrigger({
        eventName: "workflow_run",
        ref: "refs/heads/main",
        repository: REPO,
        repositoryId: REPO_ID,
        event: {
          workflow_run: workflowRunWith({
            name: "On Pull Request Review",
            path: ".github/workflows/on-pull-request-review.yml",
            event: "pull_request_target",
            conclusion,
          }),
        },
      }),
      { proceed: "false", "download-standards": "false" },
      `ignored conclusion ${conclusion}`,
    );
  }

  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_run",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        workflow_run: workflowRunWith({
          name: "On Pull Request Review",
          path: ".github/workflows/on-pull-request-review.yml",
          event: "schedule",
          conclusion: "success",
        }),
      },
    }),
    { proceed: "false", "download-standards": "false" },
    "disallowed workflow_run event",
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
          conclusion: "failure",
          head_branch: "dependabot/pip/ruff",
        }),
      },
    }),
    { proceed: "true", "download-standards": "false" },
    "PR Require Checks failure proceeds without downloading standards so resolve-merge can reconcile state",
  );

  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_run",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        workflow_run: workflowRunWith({
          name: "On Pull Request Review",
          path: ".github/workflows/on-pull-request-review.yml",
          event: "pull_request_target",
          conclusion: "success",
          head_branch: "feat/human-pr",
        }),
      },
    }),
    { proceed: "true", "download-standards": "false" },
    "On Pull Request Review completion on human branch proceeds without standards download",
  );

  assert.deepEqual(
    evaluateMergeTrigger({
      eventName: "workflow_run",
      ref: "refs/heads/main",
      repository: REPO,
      repositoryId: REPO_ID,
      event: {
        workflow_run: workflowRunWith({
          name: "On Pull Request Review",
          path: ".github/workflows/on-pull-request-review.yml",
          event: "pull_request_target",
          conclusion: "success",
          head_branch: "dependabot/pip/ruff",
        }),
      },
    }),
    { proceed: "true", "download-standards": "true" },
    "On Pull Request Review completion on Dependabot branch proceeds and downloads standards",
  );
});
