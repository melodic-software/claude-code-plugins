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
const FAMILY = "pr-unblock";

const ACTIVITIES = {
  "pr-unblock-resolve-conflicts": ["resolve-conflicts", "apply-conflict-patch", "report-escalation"],
  "pr-unblock-address-feedback": ["address-feedback", "apply-feedback-patch", "publish-feedback", "resolve-feedback-threads", "report-escalation"],
  "pr-unblock-review-dependency": ["review-dependency", "apply-dependency-patch", "apply-dependency-verdict", "report-escalation"],
  "pr-unblock-fix-ci": ["fix-ci", "apply-patch", "report-escalation"],
  "pr-unblock-sync-shared-copies": ["sync-shared-copies", "apply-shared-copies", "report-escalation"],
  "pr-unblock-fix-test-scope": ["fix-test-scope", "apply-test-scope", "report-escalation"],
};

const familySlot = (activity) => CONFIG.lanes[FAMILY].slots.find((slot) => slot.activity === activity);

test("each pr-unblock-<activity> lane block holds only its own slots, with the family block's needs cut to them, and copies the family's stage and cap", () => {
  for (const [lane, activities] of Object.entries(ACTIVITIES)) {
    const block = CONFIG.lanes[lane];
    assert.ok(block, `${lane} has a lanes block`);
    for (const key of ["stage", "max-open", "open-label", "open-kind"]) assert.equal(block[key], CONFIG.lanes[FAMILY][key], `${lane} ${key}`);
    assert.deepEqual(block.slots.map((slot) => slot.activity), activities, lane);
    for (const slot of block.slots) {
      const own = (familySlot(slot.activity).needs ?? []).filter((need) => activities.includes(need));
      assert.deepEqual(slot.needs ?? [], own, `${lane}/${slot.activity} needs`);
    }
  }
});

test("each pr-unblock-<activity> lane has the family's lane rule", () => {
  for (const lane of Object.keys(ACTIVITIES)) assert.deepEqual(LANE_RULES[lane], LANE_RULES[FAMILY], lane);
});

test("each pr-unblock-<activity> grant row lists only its own activities, each at the family row's effect, so the six together grant nothing the family row does not", () => {
  for (const [lane, activities] of Object.entries(ACTIVITIES)) {
    assert.deepEqual(Object.keys(GRANTS[lane] ?? {}).sort(), [...activities].sort(), lane);
    for (const activity of activities) assert.equal(GRANTS[lane][activity], GRANTS[FAMILY][activity], `${lane}/${activity}`);
  }
  const union = new Set(Object.values(ACTIVITIES).flat());
  assert.deepEqual([...union].sort(), Object.keys(GRANTS[FAMILY]).sort(), "the six lanes cover every activity of the family row");
});
