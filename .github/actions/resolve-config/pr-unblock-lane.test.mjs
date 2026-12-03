// test-scope: .github/actions/resolve-config/package.json
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { parse } from "yaml";

const read = (path) => parse(readFileSync(new URL(`../../${path}`, import.meta.url), "utf8"));
const PASS_THROUGH = "${{ inputs.lane }}";
const PAIRS = [
  ["pr-unblock-select.yml", "select-pr-unblock-activity"],
  ["pr-unblock-not-run.yml", "report-pr-unblock-not-run"],
];

function lanesHandedOn(reusable, actionName, callerLane) {
  const wf = read(`workflows/${reusable}`);
  const step = Object.values(wf.jobs).flatMap((job) => job.steps ?? []).find((s) => String(s.uses ?? "").endsWith(`/actions/${actionName}`));
  const actionLane = step.with.lane === PASS_THROUGH ? callerLane : step.with.lane;
  const action = read(`actions/${actionName}/action.yml`);
  return action.runs.steps.filter((s) => s.with !== undefined && "lane" in s.with).map((s) => (s.with.lane === PASS_THROUGH ? actionLane : s.with.lane));
}

test("the select and not-run reusables and their actions require a lane and default to none", () => {
  for (const [reusable, actionName] of PAIRS) {
    const input = read(`workflows/${reusable}`).on.workflow_call.inputs.lane;
    assert.deepEqual([input.required, input.default], [true, undefined], reusable);
    const actionInput = read(`actions/${actionName}/action.yml`).inputs.lane;
    assert.deepEqual([actionInput.required, actionInput.default], [true, undefined], actionName);
  }
});

test("a per-activity caller's lane reaches every config read and check run the select and not-run reusables make", () => {
  for (const [reusable, actionName] of PAIRS) {
    const lanes = lanesHandedOn(reusable, actionName, "pr-unblock-fix-ci");
    assert.ok(lanes.length > 0, `${actionName} hands a lane on`);
    assert.deepEqual(new Set(lanes), new Set(["pr-unblock-fix-ci"]), `${reusable} -> ${actionName}`);
  }
});
