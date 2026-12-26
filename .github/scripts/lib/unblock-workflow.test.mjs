// test-scope: .github/workflows/on-pull-request-unblock.yml scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { admits, evaluate } from "./gate-expression.mjs";
import { ciDepsRequire, REPO_ROOT_URL } from "./github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");

const WORKFLOW = ".github/workflows/on-pull-request-unblock.yml";
const source = readFileSync(new URL(WORKFLOW, REPO_ROOT_URL), "utf8");
const { jobs } = parse(source.replaceAll(/\['([\w-]+)'\]/g, ".$1"));
const unblock = jobs["unblock-pull-request"];
const SWITCHES_ON = { AUTOMATION_LANES_ENABLED: "true", AUTOMATION_LANES_REPO_ENABLED: "true" };
const ELIGIBLE = { proceed: "true", "pr-number": "7" };

const dispatch = { event_name: "workflow_dispatch", ref: "refs/heads/main", event: {} };
const finishedRun = (conclusion) => ({
  event_name: "workflow_run",
  ref: "refs/heads/main",
  event: { workflow_run: { conclusion } },
});

const unblockCall = ({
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
  needs["resolve-unblock"] = { outputs: starts("resolve-unblock", needs, status) ? resolved : {} };
  return starts("unblock-pull-request", needs, status)
    ? `called with ${evaluate(unblock.with["verify-proceed"], { needs })}`
    : "not called";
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
  const actual = unblockCall(run);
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
  expectCall("called with true", MANUAL_RUN, { github: dispatch, verdict: "true" });
  expectCall("not called", MANUAL_RUN, { github: dispatch, verdict: "false" });
  expectCall("not called", MANUAL_RUN, { github: dispatch, failed: true });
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

test("a finished run of a pull request still calls the unblock workflow, with no manual verdict", () => {
  for (const conclusion of ["success", "failure"])
    expectCall("called with false", FINISHED_RUN, { github: finishedRun(conclusion) });
});

test("a finished run calls nothing while a switch is off, or without an eligible pull request", () => {
  const github = finishedRun("failure");
  for (const name of Object.keys(SWITCHES_ON))
    expectCall("not called", FINISHED_RUN, { github, vars: { ...SWITCHES_ON, [name]: "false" } });
  expectCall("not called", FINISHED_RUN, { github: finishedRun("cancelled") });
  expectCall("not called", FINISHED_RUN, {
    github,
    resolved: { proceed: "false", "pr-number": "7" },
  });
  expectCall("not called", FINISHED_RUN, {
    github,
    resolved: { proceed: "true", "pr-number": "" },
  });
});
