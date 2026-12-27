// test-scope: .github/workflows/_upstream-apply-changelog-leg.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { evaluate as evalIf } from "../lib/gate-expression.mjs";
import { workflowText } from "../lib/workflow-text.mjs";

const legWf = workflowText(
  readFileSync(
    new URL("../../workflows/_upstream-apply-changelog-leg.yml", import.meta.url),
    "utf8",
  ),
);

test("apply-changelog installs the CLI with continue-on-error and gates invoke-agent-adapter on it", () => {
  const installStep = legWf.step("apply-changelog", "install-cli");
  assert.match(
    installStep.text,
    /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/install-claude-code@main\b/m,
  );
  assert.match(installStep.text, /^ {8}continue-on-error: true$/m);
  assert.equal(
    installStep.if,
    "steps.prepare.outcome == 'success' && steps.credential.outputs.present == 'true'",
  );

  const runStep = legWf.stepNamed("apply-changelog", "Run the changelog apply");
  assert.match(
    runStep.text,
    /^ {8}uses: melodic-software\/ci-workflows\/\.github\/actions\/run-automation-core@main\b/m,
  );
  assert.equal(runStep.inputs.command, "invoke-agent-adapter");
  assert.equal(
    runStep.if,
    "steps.install-cli.outcome == 'success' && steps.prepare.outcome == 'success' && steps.credential.outputs.present == 'true'",
  );
  assert.match(runStep.text, /^ {10}AUTOMATION_INVOKE_VERIFY_ISOLATION: "true"$/m);
  assert.match(runStep.text, /^ {10}AUTOMATION_INVOKE_STRICT_ISOLATION: "true"$/m);
  assert.match(runStep.text, /^ {10}AUTOMATION_INVOKE_LOCK_FILE_COMMANDS: "true"$/m);
  assert.match(runStep.text, /^ {10}AUTOMATION_INVOKE_WRITE_TRANSCRIPT_JSON: "true"$/m);
  assert.match(runStep.text, /^ {10}AUTOMATION_INVOKE_EXPORT_PATCH: "false"$/m);
});

test("apply-changelog lane-class output maps install-cli failure, adapter failure-class, step failure, and success", () => {
  const laneClassExpr = legWf.outputs("apply-changelog")["lane-class"];
  assert.equal(
    evalIf(laneClassExpr, {
      "steps.install-cli.outcome": "failure",
      "steps.run.outcome": "skipped",
      "steps.run.outputs.failure-class": "",
    }),
    "install-failed",
  );
  assert.equal(
    evalIf(laneClassExpr, {
      "steps.install-cli.outcome": "success",
      "steps.run.outcome": "success",
      "steps.run.outputs.failure-class": "max-turns",
    }),
    "max-turns",
  );
  assert.equal(
    evalIf(laneClassExpr, {
      "steps.install-cli.outcome": "success",
      "steps.run.outcome": "failure",
      "steps.run.outputs.failure-class": "",
    }),
    "other",
  );
  assert.equal(
    evalIf(laneClassExpr, {
      "steps.install-cli.outcome": "success",
      "steps.run.outcome": "success",
      "steps.run.outputs.failure-class": "",
    }),
    "",
  );
});
