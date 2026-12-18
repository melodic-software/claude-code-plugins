// test-scope: .github/workflows/measure-skill-edit.yml .github/workflows/_measure-skill-edit-propose.yml .github/workflows/upstream-apply-changelog.yml .github/workflows/_upstream-apply-changelog-select.yml .github/workflows/_upstream-apply-changelog-leg.yml .github/workflows/_upstream-apply-changelog-scrub.yml .github/workflows/pr-run-plugin-evals.yml .github/workflows/pr-run-plugin-evals-leg.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { keySwitch, runs, value } from "./model-credential.mjs";
import { workflowText } from "./workflow-text.mjs";

const read = (name) => workflowText(readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8"));
const EDIT = read("measure-skill-edit.yml");
const PROPOSE = read("_measure-skill-edit-propose.yml");
const APPLY_SELECT = read("_upstream-apply-changelog-select.yml");
const APPLY_LEG = read("_upstream-apply-changelog-leg.yml");
const SCRUB_LEG = read("_upstream-apply-changelog-scrub.yml");
const EVALS = read("pr-run-plugin-evals.yml");
const EVAL_LEG = read("pr-run-plugin-evals-leg.yml");

const KEY_STEPS = [
  [PROPOSE, "generate-edit", "key"],
  [APPLY_LEG, "apply-changelog", "credential"],
  [SCRUB_LEG, "verify-env-scrub", "credential"],
  [EVALS, "compare-prepare", "key"],
  [EVAL_LEG, "run-eval", "credential-key"],
];
const jobsUsing = (wf, text) => wf.ids.filter((id) => wf.job(id).includes(text)).map((id) => [wf, id]);
const MODEL_JOBS = [EDIT, PROPOSE, APPLY_LEG, SCRUB_LEG, EVALS, EVAL_LEG].flatMap((wf) => jobsUsing(wf, "/actions/run-claude-cli@"));
const KILL_STEPS = [[EDIT, "check-inputs"], [APPLY_SELECT, "select-release"], [EVALS, "compare-prepare"], [EVAL_LEG, "run-eval"], ...MODEL_JOBS];
const PASS_JOBS = jobsUsing(EDIT, "/_measure-skill-edit-pass.yml").map(([, id]) => id);

test("the jobs that start a model are found", () => {
  assert.equal(MODEL_JOBS.length, 3);
  assert.deepEqual(PASS_JOBS, ["measure-baseline", "measure-baseline-again", "measure-edit"]);
});

for (const [wf, job, id] of KEY_STEPS) {
  test(`${job} uses the API key only on the exact value true`, () => {
    const step = wf.step(job, "key-switch");
    assert.equal(step.env.METERED_ON, "${{ vars.METERED_API_KEYS_ENABLED }}");
    const keyOff = wf.step(job, id).inputs["key-off"];
    const off = (output) => value(keyOff, { "steps.key-switch.outputs.key-off": output });
    for (const set of ["", "false", "True", "TRUE", "true ", "1"]) assert.equal(off(keySwitch(step, set)), "true", `"${set}"`);
    assert.equal(off(keySwitch(step, "true")), "false");
    assert.equal(off(""), "true", "a switch step that did not run");
  });

  test(`${job} reads the switch before the credential`, () => {
    const names = wf.steps(job).map((s) => s.name);
    const step = wf.step(job, "key-switch");
    assert.ok(names.indexOf(step.name) < names.indexOf(wf.step(job, id).name));
    assert.equal(step.if, wf.step(job, id).if);
  });
}

for (const [wf, job] of KILL_STEPS) {
  test(`${job} stops while the provider is switched off`, () => {
    const input = wf.step(job, "kill").inputs.value;
    const lanes = (disabled, enabled) => value(input, { "vars.ANTHROPIC_PROVIDER_DISABLED": disabled, "vars.AUTOMATION_LANES_ENABLED": enabled });
    for (const enabled of ["true", "false", "", "True"]) {
      for (const disabled of ["", "false"]) assert.equal(lanes(disabled, enabled), enabled, `provider "${disabled}", lanes "${enabled}"`);
      assert.equal(lanes("true", enabled), "", `provider off, lanes "${enabled}"`);
    }
  });
}

for (const job of PASS_JOBS) {
  test(`${job} does not start while the provider is switched off`, () => {
    const starts = (disabled) =>
      runs(EDIT.jobIf(job), { "needs.check-inputs.outputs.go": "true", "needs.scan.outputs.artifact-id": "7", "vars.ANTHROPIC_PROVIDER_DISABLED": disabled });
    for (const disabled of ["", "false"]) assert.equal(starts(disabled), true, `provider "${disabled}"`);
    assert.equal(starts("true"), false);
  });
}
