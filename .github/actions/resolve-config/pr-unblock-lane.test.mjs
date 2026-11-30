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
  const reusableLane = callerLane ?? wf.on.workflow_call.inputs.lane.default;
  const step = Object.values(wf.jobs).flatMap((job) => job.steps ?? []).find((s) => String(s.uses ?? "").endsWith(`/actions/${actionName}`));
  const actionLane = step.with.lane === PASS_THROUGH ? reusableLane : step.with.lane;
  const action = read(`actions/${actionName}/action.yml`);
  return action.runs.steps
    .filter((s) => s.with !== undefined && "lane" in s.with)
    .map((s) => (s.with.lane === PASS_THROUGH ? (actionLane ?? action.inputs.lane.default) : s.with.lane));
}

test("a pr-unblock.yml call, which names no lane, still reads config and posts checks as pr-unblock", () => {
  const unblock = read("workflows/pr-unblock.yml");
  for (const [reusable, actionName] of PAIRS) {
    const calls = Object.values(unblock.jobs).filter((job) => job.uses === `./.github/workflows/${reusable}`);
    assert.ok(calls.length > 0, `pr-unblock.yml calls ${reusable}`);
    for (const call of calls) assert.equal(call.with?.lane, undefined, `a pr-unblock.yml call to ${reusable} names no lane`);
    const lanes = lanesHandedOn(reusable, actionName);
    assert.ok(lanes.length > 0, `${actionName} hands a lane on`);
    assert.deepEqual(new Set(lanes), new Set(["pr-unblock"]), `${reusable} -> ${actionName}`);
  }
});

test("a per-activity caller's lane reaches every config read and check run the select and not-run reusables make", () => {
  for (const [reusable, actionName] of PAIRS) {
    assert.deepEqual(new Set(lanesHandedOn(reusable, actionName, "pr-unblock-fix-ci")), new Set(["pr-unblock-fix-ci"]), `${reusable} -> ${actionName}`);
  }
});
