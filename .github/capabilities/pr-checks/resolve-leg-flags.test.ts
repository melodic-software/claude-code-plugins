// test-scope: .github/capabilities/pr-checks/resolve-leg-flags.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import { computeLegFlags, formatLegFlagsOutput } from "./resolve-leg-flags.ts";

test("computeLegFlags resolves ffmpeg, playwright, and lefthook flags per leg", () => {
  const plan = JSON.stringify({
    "0": "demovideo,animation",
    "1": "mediarender,browser,lefthook",
    "2": "none",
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
  assert.deepEqual(computeLegFlags(plan, "99"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    needsRaw: "",
  });
});

test("formatLegFlagsOutput formats flat boolean lines for GITHUB_OUTPUT", () => {
  const out = formatLegFlagsOutput({
    needsFfmpeg: true,
    needsPlaywright: false,
    needsLefthook: true,
    needsRaw: "demovideo,lefthook",
  });
  assert.equal(out, "needs_ffmpeg=true\nneeds_playwright=false\nneeds_lefthook=true\n");
});

test("computeLegFlags rejects malformed JSON", () => {
  assert.throws(() => computeLegFlags("{bad", "0"), /invalid LEG_PLAN JSON/);
});
