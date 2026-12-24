// test-scope: .github/workflows/on-pull-request-unblock.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { admits, evaluate } from "./gate-expression.mjs";
import { workflowText } from "./workflow-text.mjs";

const source = readFileSync(new URL("../../workflows/on-pull-request-unblock.yml", import.meta.url), "utf8");
const workflow = workflowText(source.replaceAll(/\['([\w-]+)'\]/g, ".$1"));
const SWITCHES_ON = { AUTOMATION_LANES_ENABLED: "true", AUTOMATION_LANES_REPO_ENABLED: "true" };
const ELIGIBLE = { proceed: "true", "pr-number": "7" };

const dispatch = { event_name: "workflow_dispatch", ref: "refs/heads/main", event: {} };
const finishedRun = (conclusion) => ({ event_name: "workflow_run", ref: "refs/heads/main", event: { workflow_run: { conclusion } } });

const unblockCall = ({ github, vars = SWITCHES_ON, verdict = "", failed = false, resolved = ELIGIBLE }) => {
  const verifies = admits(workflow.jobIf("verify-trigger"), { github, vars });
  const needs = { "verify-trigger": { outputs: { proceed: verifies ? verdict : "" } } };
  const status = verifies && !failed ? "success" : "failure";
  const resolves = admits(workflow.jobIf("resolve-unblock"), { github, vars, needs }, { status });
  needs["resolve-unblock"] = { outputs: resolves ? resolved : {} };
  if (!admits(workflow.jobIf("unblock-pull-request"), { github, vars, needs }, { status })) return "not called";
  return evaluate(workflow.jobInputs("unblock-pull-request")["verify-proceed"], { needs });
};

const PASSES_THE_VERDICT =
  ".github/workflows/on-pull-request-unblock.yml, job unblock-pull-request must pass the verdict of verify-trigger, because the called workflow accepts a manual run on verify-proceed alone. " +
  "Fix: list verify-trigger in needs, and set verify-proceed to \"${{ needs.verify-trigger.outputs.proceed || 'false' }}\". " +
  "Not a fix: a fixed value, or leaving the input to its default.";

test("the unblock call waits for the verdict of verify-trigger and passes it on", () => {
  assert.match(workflow.job("unblock-pull-request"), /^ {4}needs: \[(?:.*, )?verify-trigger[,\]]/m, PASSES_THE_VERDICT);
  assert.equal(workflow.jobInputs("unblock-pull-request")["verify-proceed"], "${{ needs.verify-trigger.outputs.proceed || 'false' }}", PASSES_THE_VERDICT);
});

test("a manual run calls the unblock workflow only with an accepted verdict", () => {
  assert.equal(unblockCall({ github: dispatch, verdict: "true" }), "true");
  assert.equal(unblockCall({ github: dispatch, verdict: "false" }), "not called");
  assert.equal(unblockCall({ github: dispatch, failed: true }), "not called");
});

test("a manual run whose verification is skipped does not call the unblock workflow", () => {
  assert.equal(unblockCall({ github: { ...dispatch, ref: "refs/heads/feature" }, verdict: "true" }), "not called");
  for (const name of Object.keys(SWITCHES_ON)) {
    assert.equal(unblockCall({ github: dispatch, verdict: "true", vars: { ...SWITCHES_ON, [name]: "false" } }), "not called", name);
  }
});

test("a finished run of a pull request still calls the unblock workflow, with no manual verdict", () => {
  for (const conclusion of ["success", "failure"]) assert.equal(unblockCall({ github: finishedRun(conclusion) }), "false", conclusion);
});

test("a finished run calls nothing while a switch is off, or without an eligible pull request", () => {
  const github = finishedRun("failure");
  for (const name of Object.keys(SWITCHES_ON)) assert.equal(unblockCall({ github, vars: { ...SWITCHES_ON, [name]: "false" } }), "not called", name);
  assert.equal(unblockCall({ github: finishedRun("cancelled") }), "not called");
  assert.equal(unblockCall({ github, resolved: { proceed: "false", "pr-number": "7" } }), "not called");
  assert.equal(unblockCall({ github, resolved: { proceed: "true", "pr-number": "" } }), "not called");
});
