// test-scope: .github/workflows/measure-skill-edit.yml .github/workflows/upstream-apply-changelog.yml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { keySwitch, value } from "./model-credential.mjs";
import { workflowText } from "./workflow-text.mjs";

const read = (name) => workflowText(readFileSync(new URL(`../../workflows/${name}`, import.meta.url), "utf8"));
const EDIT = read("measure-skill-edit.yml");
const APPLY = read("upstream-apply-changelog.yml");

const KEY_STEPS = [
  [EDIT, "generate-edit", "key"],
  [APPLY, "apply-changelog", "credential"],
  [APPLY, "verify-env-scrub", "credential"],
];
const KILL_STEPS = [
  [EDIT, "check-inputs"],
  [EDIT, "generate-edit"],
  [APPLY, "select-release"],
  [APPLY, "apply-changelog"],
  [APPLY, "apply-changelog-subscription"],
  [APPLY, "apply-changelog-fallback"],
  [APPLY, "verify-env-scrub"],
  [APPLY, "verify-env-scrub-subscription"],
  [APPLY, "verify-env-scrub-fallback"],
];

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

  test(`${job} reads the switch right before the credential`, () => {
    const names = wf.steps(job).map((s) => s.name);
    const step = wf.step(job, "key-switch");
    assert.equal(names.indexOf(step.name) + 1, names.indexOf(wf.step(job, id).name));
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
