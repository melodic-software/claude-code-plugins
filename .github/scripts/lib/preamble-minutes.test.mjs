// test-scope: .github/workflows/*.yml scripts/ci-deps/package.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";

import { ciDepsRequire } from "./github-test-helpers.mjs";
import { expandOptionsJson } from "./workflow-text.mjs";

const { parse } = ciDepsRequire()("yaml");
const dir = new URL("../../workflows/", import.meta.url);

function checkStepTimeoutMinutes(file, jobId, job, step) {
  const inputs = step.with ? expandOptionsJson(step.with) : {};
  const leg = inputs["leg-timeout-minutes"] ?? step.env?.AUTOMATION_INVOKE_TIMEOUT_MINUTES;
  if (leg === undefined) return false;
  const where = `${file}#${jobId} "${step.name}"`;
  const legMinutes = Number(String(leg).trim());
  assert.ok(
    Number.isInteger(legMinutes) && legMinutes > 0,
    `${where}: positive integer timeout minutes (got ${leg})`,
  );
  const stepMinutes = Number(step["timeout-minutes"]);
  const jobMinutes = Number(job["timeout-minutes"]);
  assert.ok(
    Number.isInteger(stepMinutes) && legMinutes < stepMinutes,
    `${where}: leg timeout (${legMinutes}m) must be shorter than step timeout (${stepMinutes}m)`,
  );
  if (Number.isInteger(jobMinutes)) {
    assert.ok(
      stepMinutes < jobMinutes,
      `${where}: step timeout (${stepMinutes}m) must be shorter than job timeout (${jobMinutes}m)`,
    );
  }
  const preamble = String(inputs.preamble ?? "").trimEnd();
  if (preamble) {
    const stated = [...preamble.matchAll(/\bturns and (\d+) minutes?\b/g)].map((match) => match[1]);
    assert.deepEqual(stated, [String(legMinutes)], `${where}: preamble timeout minutes`);
  }
  return true;
}

test("every adapter step's internal timeout fits strictly inside its step and job timeout", () => {
  let checked = 0;
  for (const file of readdirSync(dir).filter((name) => /\.ya?ml$/.test(name))) {
    const workflow = parse(readFileSync(new URL(file, dir), "utf8"));
    for (const [id, job] of Object.entries(workflow.jobs ?? {})) {
      for (const step of job.steps ?? []) {
        if (checkStepTimeoutMinutes(file, id, job, step)) checked++;
      }
    }
  }
  assert.ok(checked >= 2, `expected at least 2 adapter timeout steps, found ${checked}`);
});
