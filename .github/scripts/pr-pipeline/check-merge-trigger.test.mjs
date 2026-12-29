import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { admits } from "../lib/gate-expression.mjs";
import { expandOptionsJson, workflowText } from "../lib/workflow-text.mjs";
import { evaluateMergeTrigger, loadSelfMergingAppIds } from "./check-merge-trigger.mjs";

function findRepoRoot(startUrl) {
  let dir = dirname(fileURLToPath(startUrl));
  while (true) {
    if (existsSync(join(dir, "config", "pr-pipeline.yaml")) || existsSync(join(dir, ".git"))) {
      return dir;
    }
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const PIPELINE_YAML_PATH = join(findRepoRoot(import.meta.url), "config", "pr-pipeline.yaml");

const CAPTURED_PR = JSON.parse(
  readFileSync(new URL("./fixtures/pull-request-sample.json", import.meta.url), "utf8"),
);
const CAPTURED_RUN = JSON.parse(
  readFileSync(new URL("./fixtures/workflow-run-sample.json", import.meta.url), "utf8"),
);

const readWorkflow = (name) =>
  workflowText(readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8"));
const RESOLVER = readWorkflow("_resolve-merge.yml");
const RESOLVE_MERGE_IF = RESOLVER.jobIf("resolve-merge");
const CHECKS = { name: "PR Require Checks", path: ".github/workflows/pr-require-checks.yml" };
const QUEUE_REUSE_CHECKS = { ...CHECKS, name: `${CAPTURED_RUN.head_sha}: ${CHECKS.name}` };
const REVIEW = {
  name: "On Pull Request Review",
  path: ".github/workflows/on-pull-request-review.yml",
};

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

function startsResolver(event_name, event) {
  return admits(RESOLVE_MERGE_IF, {
    github: { event_name, event },
    vars: { AUTOMATION_LANES_ENABLED: "true", AUTOMATION_LANES_REPO_ENABLED: "true" },
  });
}

test("resolve-merge admits direct triggers without a workflow_run", () => {
  assert.equal(startsResolver("workflow_dispatch", {}), true);
  assert.equal(
    startsResolver("pull_request_target", { pull_request: { user: { login: "dependabot[bot]" } } }),
    true,
  );
});

test("WORKFLOWS_DISABLED stops the merge resolver, except in a manual run", () => {
  const condition = readWorkflow("on-pull-request-merge.yml").jobIf("resolve-merge");
  const calls = (event_name, WORKFLOWS_DISABLED) =>
    admits(condition, { github: { event_name }, vars: { WORKFLOWS_DISABLED } });
  for (const event of ["workflow_run", "pull_request_target"]) {
    assert.equal(calls(event, "true"), false, event);
    assert.equal(calls(event, "false"), true, event);
    assert.equal(calls(event, undefined), true, event);
  }
  assert.equal(calls("workflow_dispatch", "true"), true);
});

test("the merge job passes what the resolver read, inside options-json only", () => {
  const job = readWorkflow("on-pull-request-merge.yml").job("merge-pull-request");
  const options = expandOptionsJson({ "options-json": /^ {6}options-json: (.*)$/m.exec(job)[1] });
  for (const name of ["base-ref", "verify-hold", "is-fork", "is-draft"]) {
    assert.equal(options[name], `\${{ needs.resolve-merge.outputs['${name}'] }}`);
  }
  assert.equal(options["broker-url"], `\${{ vars.LANES_BROKER_URL }}`);
  assert.equal(options["broker-audience"], `\${{ vars.LANES_BROKER_AUDIENCE }}`);
  assert.doesNotMatch(job, /^ {6}base-ref:/m);
  assert.equal(
    RESOLVER.outputs("resolve-merge")["base-ref"],
    `\${{ steps.resolve.outputs['base-ref'] }}`,
  );
});

test("merge resolver runs of different triggers neither cancel nor block each other", () => {
  const job = RESOLVER.job("resolve-merge");
  assert.match(job, /^ {6}cancel-in-progress: false$/m);
  assert.match(job, /^ {6}group: .*github\.event\.workflow_run\.workflow_id/m);
});

function evaluateRun(workflow_run) {
  return evaluateMergeTrigger({
    eventName: "workflow_run",
    ref: "refs/heads/main",
    repository: REPO,
    repositoryId: REPO_ID,
    event: { workflow_run },
  });
}

const SKIP = { proceed: "false", "download-standards": "false" };
const PROCEED = { proceed: "true", "download-standards": "false" };
const WITH_STANDARDS = { proceed: "true", "download-standards": "true" };
const regular = "feat/regular-pr";
const dependabot = "dependabot/pip/ruff";
for (const [workflow, head_branch, conclusion, expected] of [
  [CHECKS, regular, "success", SKIP],
  [CHECKS, dependabot, "success", WITH_STANDARDS],
  [CHECKS, dependabot, "failure", PROCEED],
  [QUEUE_REUSE_CHECKS, regular, "success", SKIP],
  [QUEUE_REUSE_CHECKS, dependabot, "success", WITH_STANDARDS],
  [QUEUE_REUSE_CHECKS, regular, "failure", PROCEED],
  [REVIEW, regular, "success", PROCEED],
  [REVIEW, dependabot, "success", WITH_STANDARDS],
]) {
  const proceed = expected.proceed === "true";
  const label = `${workflow.name} pull_request ${conclusion} on ${head_branch}`;
  const run = workflowRunWith({ ...workflow, event: "pull_request", conclusion, head_branch });
  test(`resolve-merge ${proceed ? "starts" : "skips"} for ${label}`, () => {
    assert.equal(startsResolver("workflow_run", { workflow_run: run }), proceed);
  });
  test(`merge trigger ${proceed ? "proceeds" : "skips"} for ${label}`, () => {
    assert.deepEqual(evaluateRun(run), expected);
  });
}

for (const workflow of [CHECKS, QUEUE_REUSE_CHECKS]) {
  for (const conclusion of ["success", "failure"]) {
    test(`merge trigger skips ${workflow.name} merge_group ${conclusion}`, () => {
      const run = workflowRunWith({
        ...workflow,
        event: "merge_group",
        head_branch: `gh-readonly-queue/main/pr-${CAPTURED_PR.number}-${CAPTURED_RUN.head_sha}`,
        conclusion,
      });
      assert.deepEqual(evaluateRun(run), SKIP);
    });
  }
}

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

test("merge trigger skips ignored review conclusions and disallowed events", () => {
  for (const conclusion of ["skipped", "cancelled", "neutral"]) {
    assert.deepEqual(
      evaluateRun(workflowRunWith({ ...REVIEW, event: "pull_request_target", conclusion })),
      SKIP,
      `ignored conclusion ${conclusion}`,
    );
  }
  assert.deepEqual(
    evaluateRun(workflowRunWith({ ...REVIEW, event: "schedule", conclusion: "success" })),
    SKIP,
    "disallowed workflow_run event",
  );
});

test("pull_request_target review success downloads standards only for Dependabot", () => {
  for (const [head_branch, expected] of [
    [regular, PROCEED],
    [dependabot, WITH_STANDARDS],
  ]) {
    const run = workflowRunWith({
      ...REVIEW,
      event: "pull_request_target",
      conclusion: "success",
      head_branch,
    });
    assert.deepEqual(evaluateRun(run), expected);
  }
});
