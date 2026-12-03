// test-scope: .github/actions/resolve-config/package.json
// test-scope: docs/conventions/pr-pipeline.yaml
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { parse } from "yaml";

const read = (relative) => readFileSync(new URL(relative, import.meta.url), "utf8");
const CONFIG = parse(read("../../../docs/conventions/pr-pipeline.yaml"));
const LANE_RULES = JSON.parse(read("./lane-rules.json"));
const GRANTS = JSON.parse(read("./lane-grants.json"))["1277265216"].lanes;

const ACTIVITIES = {
  "pr-unblock-resolve-conflicts": ["resolve-conflicts", "apply-conflict-patch", "report-escalation"],
  "pr-unblock-address-feedback": ["address-feedback", "apply-feedback-patch", "publish-feedback", "resolve-feedback-threads", "report-escalation"],
  "pr-unblock-review-dependency": ["review-dependency", "apply-dependency-patch", "apply-dependency-verdict", "report-escalation"],
  "pr-unblock-fix-ci": ["fix-ci", "apply-patch", "report-escalation"],
  "pr-unblock-sync-shared-copies": ["sync-shared-copies", "apply-shared-copies", "report-escalation"],
  "pr-unblock-fix-test-scope": ["fix-test-scope", "apply-test-scope", "report-escalation"],
};

const RETIRED_BLOCK = { stage: "fix" };
const RETIRED_RULE = { stage: "fix", "forbidden-effects": ["merge"], never: "Merges" };
const RETIRED_NEEDS = {
  "apply-conflict-patch": ["resolve-conflicts"],
  "apply-feedback-patch": ["address-feedback"],
  "publish-feedback": ["address-feedback", "apply-feedback-patch"],
  "resolve-feedback-threads": ["publish-feedback"],
  "apply-dependency-patch": ["review-dependency"],
  "apply-dependency-verdict": ["review-dependency", "apply-dependency-patch"],
  "apply-patch": ["fix-ci"],
  "apply-shared-copies": ["sync-shared-copies"],
  "apply-test-scope": ["fix-test-scope"],
  "report-escalation": ["resolve-conflicts", "apply-conflict-patch", "address-feedback", "publish-feedback", "review-dependency", "apply-dependency-verdict", "fix-ci", "apply-patch", "sync-shared-copies", "apply-shared-copies", "fix-test-scope", "apply-test-scope"],
};
const RETIRED_EFFECTS = {
  "resolve-conflicts": "read",
  "apply-conflict-patch": "mutate-branch",
  "address-feedback": "read",
  "apply-feedback-patch": "mutate-branch",
  "publish-feedback": "publish-artifact",
  "resolve-feedback-threads": "mutate-branch",
  "review-dependency": "read",
  "apply-dependency-patch": "mutate-branch",
  "apply-dependency-verdict": "publish-artifact",
  "fix-ci": "read",
  "apply-patch": "mutate-branch",
  "sync-shared-copies": "read",
  "apply-shared-copies": "mutate-branch",
  "fix-test-scope": "read",
  "apply-test-scope": "mutate-branch",
  "report-escalation": "publish-artifact",
};

test("each pr-unblock-<activity> lane block holds only its own slots, with the retired lane's needs cut to them, its stage, and no global needs-human cap", () => {
  assert.deepEqual(CONFIG.lanes["pr-unblock"], { stage: "fix" }, "pr-unblock is only the sandbox's lane here: a stage, no slots");
  for (const [lane, activities] of Object.entries(ACTIVITIES)) {
    const block = CONFIG.lanes[lane];
    assert.ok(block, `${lane} has a lanes block`);
    for (const [key, value] of Object.entries(RETIRED_BLOCK)) assert.equal(block[key], value, `${lane} ${key}`);
    for (const key of ["max-open", "open-label", "open-kind"]) assert.equal(block[key], undefined, `${lane} ${key} omitted`);
    assert.deepEqual(block.slots.map((slot) => slot.activity), activities, lane);
    for (const slot of block.slots) {
      const own = (RETIRED_NEEDS[slot.activity] ?? []).filter((need) => activities.includes(need));
      assert.deepEqual(slot.needs ?? [], own, `${lane}/${slot.activity} needs`);
    }
  }
});

test("each pr-unblock-<activity> lane has the retired lane's rule", () => {
  for (const lane of Object.keys(ACTIVITIES)) assert.deepEqual(LANE_RULES[lane], RETIRED_RULE, lane);
});

test("each pr-unblock-<activity> grant row lists only its own activities, each at the retired row's effect, and the retired row is gone", () => {
  assert.equal(GRANTS["pr-unblock"], undefined);
  for (const [lane, activities] of Object.entries(ACTIVITIES)) {
    assert.deepEqual(Object.keys(GRANTS[lane] ?? {}).sort(), [...activities].sort(), lane);
    for (const activity of activities) assert.equal(GRANTS[lane][activity], RETIRED_EFFECTS[activity], `${lane}/${activity}`);
  }
  const union = new Set(Object.values(ACTIVITIES).flat());
  assert.deepEqual([...union].sort(), Object.keys(RETIRED_EFFECTS).sort(), "the six lanes cover every activity of the retired row");
});
