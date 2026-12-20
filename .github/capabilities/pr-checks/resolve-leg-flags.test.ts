// test-scope: .github/capabilities/pr-checks/resolve-leg-flags.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import { computeLegFlags, formatLegFlagsOutput } from "./resolve-leg-flags.ts";

test("computeLegFlags resolves ffmpeg, playwright, lefthook, and cacheScope per leg", () => {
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
    cacheScope: "animation-demovideo",
    needsRaw: "demovideo,animation",
  });
  assert.deepEqual(computeLegFlags(plan, "1"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: true,
    cacheScope: "browser-lefthook-mediarender",
    needsRaw: "mediarender,browser,lefthook",
  });
  assert.deepEqual(computeLegFlags(plan, "2"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    cacheScope: "base",
    needsRaw: "none",
  });
  assert.deepEqual(computeLegFlags(plan, "3"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: false,
    cacheScope: "mediarender",
    needsRaw: "mediarender",
  });
  assert.deepEqual(computeLegFlags(plan, "99"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    cacheScope: "base",
    needsRaw: "",
  });
});

test("formatLegFlagsOutput formats flat lines for GITHUB_OUTPUT", () => {
  const out = formatLegFlagsOutput({
    needsFfmpeg: true,
    needsPlaywright: false,
    needsLefthook: true,
    cacheScope: "demovideo-lefthook",
    needsRaw: "demovideo,lefthook",
  });
  assert.equal(
    out,
    "needs_ffmpeg=true\nneeds_playwright=false\nneeds_lefthook=true\ncache_scope=demovideo-lefthook\n",
  );
});

test("computeLegFlags rejects malformed JSON", () => {
  assert.throws(() => computeLegFlags("{bad", "0"), /invalid LEG_PLAN JSON/);
});
