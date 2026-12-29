// test-scope: .github/workflows/on-pull-request-unblock.yml .github/workflows/_resolve-unblock.yml .github/scripts/pr-pipeline/resolve-unblock.sh .github/scripts/pr-pipeline/lib-verdict.sh .github/scripts/pr-pipeline/dependabot-policy.mjs shared-files.json shared-files.mjs .github/scripts/lib/pipeline-libraries.mjs .github/scripts/pr-pipeline/fixtures/gql-pr-21065.json .github/scripts/lib/fixtures/trusted-actors.json scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { admits, evaluate } from "./gate-expression.mjs";
import { ciDepsRequire, REPO_ROOT_URL, tempDir } from "./github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");

const WORKFLOW = ".github/workflows/on-pull-request-unblock.yml";
const readWorkflow = (path) =>
  parse(readFileSync(new URL(path, REPO_ROOT_URL), "utf8").replaceAll(/\['([\w-]+)'\]/g, ".$1"));
const { jobs, on } = readWorkflow(WORKFLOW);
const unblock = jobs["unblock-pull-request"];
const resolver = readWorkflow(".github/workflows/_resolve-unblock.yml").jobs["resolve-unblock"];
const SWITCHES_ON = { AUTOMATION_LANES_ENABLED: "true", AUTOMATION_LANES_REPO_ENABLED: "true" };
const ELIGIBLE = { proceed: "true", "pr-number": "7" };

const MAIN_REF = "refs/heads/main";
const PULL_REQUEST = "pull_request";
const MERGE_SHA = "0123456789abcdef0123456789abcdef01234567";
const dispatch = { event_name: "workflow_dispatch", ref: MAIN_REF, event: {} };
const CHECKS = { name: "PR Require Checks", path: ".github/workflows/pr-require-checks.yml" };
const QUEUE_REUSE_CHECKS = { ...CHECKS, name: `${MERGE_SHA}: ${CHECKS.name}` };
const REVIEW = {
  name: "On Pull Request Review",
  path: ".github/workflows/on-pull-request-review.yml",
};
const REVIEW_SIGNAL = { name: "On Review Signal", path: ".github/workflows/on-review-signal.yml" };
const finishedRun = ({ name, path }, conclusion, event = PULL_REQUEST) => ({
  event_name: "workflow_run",
  ref: MAIN_REF,
  event: { workflow_run: { name, path, conclusion, event } },
});

const runWorkflow = ({
  github,
  vars = SWITCHES_ON,
  verdict = "",
  failed = false,
  resolved = ELIGIBLE,
}) => {
  const starts = (job, needs, status) =>
    admits(jobs[job].if ?? "", { github, vars, needs }, { status });
  const verifies = starts("verify-trigger", {}, "success");
  const needs = { "verify-trigger": { outputs: { proceed: verifies ? verdict : "" } } };
  const status = verifies && !failed ? "success" : "failure";
  const inputs = { "verify-proceed": needs["verify-trigger"].outputs.proceed };
  const resolves =
    starts("resolve-unblock", needs, status) && admits(resolver.if, { github, vars, inputs });
  needs["resolve-unblock"] = { outputs: resolves ? resolved : {} };
  const call = starts("unblock-pull-request", needs, status)
    ? `called with ${evaluate(unblock.with["verify-proceed"], { needs })}`
    : "not called";
  return { resolves, call };
};

const VERDICT = `\${{ needs.verify-trigger.outputs.proceed || 'false' }}`;
const PASSES_THE_VERDICT =
  `${WORKFLOW}, job unblock-pull-request must pass the verdict of verify-trigger, because the called workflow accepts a manual run on verify-proceed alone. ` +
  `Fix: list verify-trigger in needs, and set verify-proceed to "${VERDICT}". ` +
  "Not a fix: a fixed value, or leaving the input to its default.";

const MANUAL_RUN =
  "a manual run calls the unblock workflow only from main, with both lane switches on and proceed == 'true' from verify-trigger";
const FINISHED_RUN =
  "a finished run calls the unblock workflow with 'false', although verify-trigger is skipped (hence !cancelled()), and only with both lane switches on, a listed conclusion and an eligible pull request";

const expectCall = (expected, rule, run) => {
  const { call: actual } = runWorkflow(run);
  assert.equal(
    actual,
    expected,
    `${WORKFLOW}: the unblock workflow is ${actual}, expected ${expected}, for ${JSON.stringify(run)}. Rule: ${rule}. ` +
      "Fix: correct the `if` of verify-trigger, resolve-unblock or unblock-pull-request that breaks the rule. " +
      "Not a fix: changing the expected value or removing the case.",
  );
};

test("the unblock call waits for the verdict of verify-trigger and passes it on", () => {
  assert.ok([unblock.needs].flat().includes("verify-trigger"), PASSES_THE_VERDICT);
  assert.equal(unblock.with["verify-proceed"], VERDICT, PASSES_THE_VERDICT);
});

test("a manual run calls the unblock workflow only with an accepted verdict", () => {
  assert.equal(runWorkflow({ github: dispatch, verdict: "true" }).resolves, true);
  expectCall("called with true", MANUAL_RUN, { github: dispatch, verdict: "true" });
  expectCall("not called", MANUAL_RUN, { github: dispatch, verdict: "false" });
  expectCall("not called", MANUAL_RUN, { github: dispatch, failed: true });
});

test("WORKFLOWS_DISABLED stops a finished run and lets a manual run through", () => {
  const vars = { ...SWITCHES_ON, WORKFLOWS_DISABLED: "true" };
  const finished = { github: finishedRun(REVIEW, "success"), vars };
  assert.equal(runWorkflow(finished).resolves, false);
  expectCall("not called", FINISHED_RUN, finished);
  expectCall("called with true", MANUAL_RUN, { github: dispatch, verdict: "true", vars });
});

test("a manual run whose verification is skipped does not call the unblock workflow", () => {
  expectCall("not called", MANUAL_RUN, {
    github: { ...dispatch, ref: "refs/heads/feature" },
    verdict: "true",
  });
  for (const name of Object.keys(SWITCHES_ON)) {
    expectCall("not called", MANUAL_RUN, {
      github: dispatch,
      verdict: "true",
      vars: { ...SWITCHES_ON, [name]: "false" },
    });
  }
});

for (const [event, workflow] of [
  [PULL_REQUEST, QUEUE_REUSE_CHECKS],
  [PULL_REQUEST, CHECKS],
  ["merge_group", CHECKS],
]) {
  for (const [conclusion, resolves] of [
    ["success", false],
    ["failure", true],
    ["timed_out", true],
    ["action_required", true],
    ["startup_failure", true],
    ["cancelled", false],
  ]) {
    test(`${workflow.name} ${event} ${conclusion} ${resolves ? "starts" : "skips"} the resolver`, () => {
      assert.ok(on.workflow_run.workflows.includes(CHECKS.name));
      const github = finishedRun(workflow, conclusion, event);
      assert.equal(runWorkflow({ github }).resolves, resolves);
    });
  }
}

for (const github of [
  finishedRun(REVIEW, "success"),
  finishedRun(REVIEW, "failure"),
  finishedRun(REVIEW_SIGNAL, "success", "pull_request_review"),
]) {
  const { name, conclusion } = github.event.workflow_run;
  test(`${name} ${conclusion} starts the resolver without a manual verdict`, () => {
    assert.ok(on.workflow_run.workflows.includes(name));
    expectCall("called with false", FINISHED_RUN, { github });
  });
}

test("a finished run calls nothing while a switch is off, or without an eligible pull request", () => {
  const github = finishedRun(CHECKS, "failure");
  for (const name of Object.keys(SWITCHES_ON))
    expectCall("not called", FINISHED_RUN, { github, vars: { ...SWITCHES_ON, [name]: "false" } });
  expectCall("not called", FINISHED_RUN, { github: finishedRun(REVIEW, "cancelled") });
  expectCall("not called", FINISHED_RUN, {
    github,
    resolved: { proceed: "false", "pr-number": "7" },
  });
  expectCall("not called", FINISHED_RUN, {
    github,
    resolved: { proceed: "true", "pr-number": "" },
  });
});

for (const [reason, change] of [
  ["is draft", (pr) => Object.assign(pr, { isDraft: true })],
  ["author is not trusted", (pr) => Object.assign(pr.author, { databaseId: null })],
  ["carries a hold label", (pr) => pr.labels.nodes.push({ name: "security: outside-actor" })],
]) {
  test(`the resolver rejects the PR when it reports "${reason}"`, () => {
    const read = (path) => JSON.parse(readFileSync(new URL(path, REPO_ROOT_URL), "utf8"));
    const actors = ".github/scripts/lib/fixtures/trusted-actors.json";
    const response = read(".github/scripts/pr-pipeline/fixtures/gql-pr-21065.json");
    const pr = response.data.repository.pullRequest;
    pr.author.databaseId = read(actors).actors[0].id;
    pr.files.nodes = [];
    change(pr);
    const output = join(tempDir("unblock-"), "output");
    const log = execFileSync(
      "bash",
      [
        "-c",
        'gh() { [[ "$2" == graphql ]] && cat; }; source "$0"',
        ".github/scripts/pr-pipeline/resolve-unblock.sh",
      ],
      {
        cwd: REPO_ROOT_URL,
        encoding: "utf8",
        input: JSON.stringify(response),
        env: {
          PATH: process.env.PATH,
          HOME: process.env.HOME,
          GITHUB_OUTPUT: output,
          GITHUB_REPOSITORY: pr.baseRepository.nameWithOwner,
          TRUSTED_ACTORS_FILE: actors,
          EVENT_NAME: dispatch.event_name,
          INPUT_PR: ELIGIBLE["pr-number"],
        },
      },
    );
    assert.ok(log.includes(reason), log);
    assert.equal(readFileSync(output, "utf8").trim(), "proceed=false");
  });
}
