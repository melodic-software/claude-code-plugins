// test-scope: .github/capabilities/pr-checks/resolve-leg-flags.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import { computeLegFlags, formatLegFlagsOutput } from "./resolve-leg-flags.ts";

test("computeLegFlags resolves ffmpeg, playwright, and lefthook per leg without cacheScope", () => {
  const plan = JSON.stringify({
    "0": "demovideo,animation",
    "1": "mediarender,browser,lefthook",
    "2": "none",
    "3": "mediarender",
  });
  assert.deepEqual(computeLegFlags(plan, "0"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: false,
    needsRaw: "demovideo,animation",
  });
  assert.deepEqual(computeLegFlags(plan, "1"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: true,
    needsRaw: "mediarender,browser,lefthook",
  });
  assert.deepEqual(computeLegFlags(plan, "2"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    needsRaw: "none",
  });
  assert.deepEqual(computeLegFlags(plan, "3"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: false,
    needsRaw: "mediarender",
  });
  assert.deepEqual(computeLegFlags(plan, "99"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    needsRaw: "",
  });
});

test("formatLegFlagsOutput formats flat lines for GITHUB_OUTPUT without cache_scope", () => {
  const flags = computeLegFlags(JSON.stringify({ "0": "demovideo,lefthook" }), "0");
  const out = formatLegFlagsOutput(flags);
  assert.equal(out, "needs_ffmpeg=true\nneeds_playwright=false\nneeds_lefthook=true\n");
  assert.doesNotMatch(out, /cache_scope/);
});

test("computeLegFlags rejects malformed JSON", () => {
  assert.throws(() => computeLegFlags("{bad", "0"), /invalid LEG_PLAN JSON/);
});
