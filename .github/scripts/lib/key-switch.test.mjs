// test-scope: .github/workflows/measure-skill-edit.yml .github/workflows/upstream-apply-changelog.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { keySwitch, runs, value } from "./model-credential.mjs";
import { workflowText } from "./workflow-text.mjs";

const read = (name) => workflowText(readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8"));
const EDIT = read("measure-skill-edit.yml");
const APPLY = read("upstream-apply-changelog.yml");

const KEY_STEPS = [
  [EDIT, "generate-edit", "key"],
  [APPLY, "apply-changelog", "credential"],
  [APPLY, "verify-env-scrub", "credential"],
];
const jobsUsing = (wf, text) => wf.ids.filter((id) => wf.job(id).includes(text)).map((id) => [wf, id]);
const MODEL_JOBS = [EDIT, APPLY].flatMap((wf) => jobsUsing(wf, "/actions/run-claude-cli@"));
const KILL_STEPS = [[EDIT, "check-inputs"], [APPLY, "select-release"], ...MODEL_JOBS];
const PASS_JOBS = jobsUsing(EDIT, "/_measure-skill-edit-pass.yml ").map(([, id]) => id);

test("the jobs that start a model are found", () => {
  assert.equal(MODEL_JOBS.length, 7);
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

test("a release is not recorded as failed while the provider is switched off", () => {
  const records = (disabled) =>
    runs(APPLY.jobIf("record-failure"), {
      "needs.select-release.outputs.proceed": "true",
      "needs.publish.outputs.done": "",
      "needs.apply-changelog.result": "success",
      "needs.apply-changelog-subscription.result": "skipped",
      "needs.apply-changelog-fallback.result": "skipped",
      "vars.ANTHROPIC_PROVIDER_DISABLED": disabled,
    });
  for (const disabled of ["", "false"]) assert.equal(records(disabled), true, `provider "${disabled}"`);
  assert.equal(records("true"), false);
});
