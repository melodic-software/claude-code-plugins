// test-scope: .github/capabilities/pr-checks/resolve-partition-flags.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import { computePartitionFlags, formatPartitionFlagsOutput } from "./resolve-partition-flags.ts";

test("computePartitionFlags resolves ffmpeg, playwright, and lefthook per partition without cacheScope", () => {
  const plan = JSON.stringify({
    "media-and-video": "demovideo,animation",
    "planning-browser": "mediarender,browser,lefthook",
    guardrails: "",
    "media-render": "mediarender",
  });
  assert.deepEqual(computePartitionFlags(plan, "media-and-video"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: false,
    needsRaw: "demovideo,animation",
  });
  assert.deepEqual(computePartitionFlags(plan, "planning-browser"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: true,
    needsRaw: "mediarender,browser,lefthook",
  });
  assert.deepEqual(computePartitionFlags(plan, "guardrails"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    needsRaw: "",
  });
  assert.deepEqual(computePartitionFlags(plan, "media-render"), {
    needsFfmpeg: true,
    needsPlaywright: true,
    needsLefthook: false,
    needsRaw: "mediarender",
  });
  assert.deepEqual(computePartitionFlags(plan, "unknown"), {
    needsFfmpeg: false,
    needsPlaywright: false,
    needsLefthook: false,
    needsRaw: "",
  });
});

test("formatPartitionFlagsOutput formats flat lines for GITHUB_OUTPUT without cache_scope", () => {
  const flags = computePartitionFlags(
    JSON.stringify({ "media-and-video": "demovideo,lefthook" }),
    "media-and-video",
  );
  const out = formatPartitionFlagsOutput(flags);
  assert.equal(out, "needs_ffmpeg=true\nneeds_playwright=false\nneeds_lefthook=true\n");
  assert.doesNotMatch(out, /cache_scope/);
});

test("computePartitionFlags rejects malformed JSON", () => {
  assert.throws(() => computePartitionFlags("{bad", "guardrails"), /invalid PARTITION_NEEDS JSON/);
});
