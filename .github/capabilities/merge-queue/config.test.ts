// test-scope: .github/capabilities/merge-queue/config.ts lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml docs/conventions/pr-pipeline/pr-pipeline.schema.json
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  DEFAULT_MERGE_QUEUE_POLICY,
  MergeQueueConfigError,
  loadMergeQueuePolicyFile,
  loadMergeQueuePolicyFromYaml,
  loadPipelineMergeQueueConfig,
  loadPipelineMergeQueueConfigFromYaml,
  matchesOwnedBranchPrefix,
  parseMergeQueuePolicy,
  parseMergeQueuePolicyResult,
  parsePipelineIssueFieldIds,
  parsePipelineMergeQueuePolicy,
  parsePipelineSelfMergingAppIds,
} from "./config.ts";

const PIPELINE_YAML_PATH = fileURLToPath(
  new URL("../../../docs/conventions/pr-pipeline.yaml", import.meta.url),
);
const SCHEMA_JSON_PATH = fileURLToPath(
  new URL("../../../docs/conventions/pr-pipeline/pr-pipeline.schema.json", import.meta.url),
);

test("omitted merge-queue section produces deeply immutable safe defaults", () => {
  const policy = parseMergeQueuePolicy(undefined);
  assert.deepEqual(policy, DEFAULT_MERGE_QUEUE_POLICY);
  assert.equal(Object.isFrozen(policy), true);
  assert.equal(Object.isFrozen(policy.actionableRemovalReasons), true);
  assert.equal(Object.isFrozen(policy.unblock), true);
  assert.equal(Object.isFrozen(policy.releaseCircuitBreaker), true);
  assert.equal(Object.isFrozen(policy.releaseCircuitBreaker.blockerIssue), true);
  assert.equal(Object.isFrozen(policy.watchdog), true);
});

test("loads live docs/conventions/pr-pipeline.yaml cleanly and matches schema defaults", () => {
  const loaded = loadPipelineMergeQueueConfig(PIPELINE_YAML_PATH);
  const policy = loadMergeQueuePolicyFile(PIPELINE_YAML_PATH);
  assert.deepEqual(policy, DEFAULT_MERGE_QUEUE_POLICY);
  assert.deepEqual(loaded.policy, DEFAULT_MERGE_QUEUE_POLICY);
  assert.equal(typeof loaded.issueFieldIds.workStatusFieldId, "number");
  assert.ok((loaded.issueFieldIds.workStatusFieldId ?? 0) > 0);
  assert.ok(loaded.selfMergingAppIds.length >= 1);

  const schema = JSON.parse(readFileSync(SCHEMA_JSON_PATH, "utf8")) as {
    $defs: { "merge-queue": { properties: Record<string, { default?: unknown }> } };
  };
  const mqSchema = schema.$defs["merge-queue"].properties;
  assert.deepEqual(policy.actionableRemovalReasons, mqSchema["actionable-removal-reasons"]?.default);
  assert.deepEqual(policy.ownedBranchPrefixes, mqSchema["owned-branch-prefixes"]?.default);
});

test("parsePipelineIssueFieldIds and parsePipelineSelfMergingAppIds extract valid IDs and ignore malformed entries", () => {
  const loaded = loadPipelineMergeQueueConfigFromYaml(`
version: 2
models:
  issue-status:
    field-id: 111222
  issue-priority:
    field-id: 333444
adoption:
  self-merging-apps: [101, 202, 101]
`);
  assert.deepEqual(loaded.issueFieldIds, { workStatusFieldId: 111222, priorityFieldId: 333444 });
  assert.deepEqual(loaded.selfMergingAppIds, [101, 202]);

  assert.deepEqual(parsePipelineIssueFieldIds(null), {});
  assert.deepEqual(parsePipelineIssueFieldIds({ models: { "issue-status": { "field-id": -1 } } }), {
    workStatusFieldId: undefined,
    priorityFieldId: undefined,
  });
  assert.deepEqual(parsePipelineSelfMergingAppIds({ adoption: { "self-merging-apps": ["bad", 0, 7] } }), [7]);
});

test("partial overrides merge cleanly with defaults and compose merge.synced-copy.branch when owned prefixes are omitted", () => {
  const yaml = `
version: 2
merge:
  synced-copy:
    apps: [12345]
    branch: chore/custom-sync
merge-queue:
  unblock:
    stale-base-sync: none
    conflict-action: resolve
  release-circuit-breaker:
    trip-after-ejections: 4
    blocker-issue:
      bypass-label: ""
  watchdog:
    stranded-pr-grace-minutes: 90
`;
  const policy = loadMergeQueuePolicyFromYaml(yaml);
  assert.equal(policy.unblock.staleBaseSync, "none");
  assert.equal(policy.unblock.conflictAction, "resolve");
  assert.equal(policy.unblock.enabled, true);
  assert.equal(policy.releaseCircuitBreaker.tripAfterEjections, 4);
  assert.equal(policy.releaseCircuitBreaker.maxRebuildsPerBase, 1);
  assert.equal(policy.releaseCircuitBreaker.blockerIssue.bypassLabel, "");
  assert.equal(policy.watchdog.strandedPrGraceMinutes, 90);
  assert.equal(policy.watchdog.releasePrMaxAgeHours, 6);
  assert.equal(policy.ownedBranchPrefixes.includes("chore/custom-sync"), true);
});

test("rejects invalid types, out-of-range thresholds, unknown enums, duplicates, and unknown keys", () => {
  const result = parseMergeQueuePolicyResult({
    "unknown-root": true,
    "actionable-removal-reasons": ["failed_checks", "FAILED_CHECKS", ""],
    unblock: {
      enabled: "yes",
      "stale-base-sync": "rebase",
      "conflict-action": "auto",
      "protected-file-action": "delete",
      "extra-key": 1,
    },
    "release-circuit-breaker": {
      "max-rebuilds-per-base": -1,
      "trip-after-ejections": 0,
      "trip-after-same-check-failures": 99,
      "blocker-issue": {
        priority: "urgent",
        "work-status": "Not Kebab",
      },
    },
    watchdog: {
      "release-pr-max-age-hours": 0,
      "stranded-pr-grace-minutes": 9999,
    },
  });

  assert.equal(result.ok, false);
  if (!result.ok) {
    assert.ok(result.errors.some((e) => e.includes("unknown-root")));
    assert.ok(result.errors.some((e) => e.includes("duplicate item")));
    assert.ok(result.errors.some((e) => e.includes("stale-base-sync")));
    assert.ok(result.errors.some((e) => e.includes("conflict-action")));
    assert.ok(result.errors.some((e) => e.includes("protected-file-action")));
    assert.ok(result.errors.some((e) => e.includes("trip-after-ejections")));
    assert.ok(result.errors.some((e) => e.includes("priority")));
    assert.ok(result.errors.some((e) => e.includes("work-status")));
    assert.ok(result.errors.some((e) => e.includes("stranded-pr-grace-minutes")));
  }

  assert.throws(() => parseMergeQueuePolicy("not-an-object"), MergeQueueConfigError);
  assert.throws(() => parsePipelineMergeQueuePolicy(42), MergeQueueConfigError);
  assert.throws(() => loadMergeQueuePolicyFromYaml("bad: [unclosed"), MergeQueueConfigError);
});

test("matchesOwnedBranchPrefix distinguishes slash-terminated prefixes from exact branch roots", () => {
  const prefixes = ["release/", "chore/standards-sync"];
  assert.equal(matchesOwnedBranchPrefix("release/plugins", prefixes), true);
  assert.equal(matchesOwnedBranchPrefix("release/v2/hotfix", prefixes), true);
  assert.equal(matchesOwnedBranchPrefix("release", prefixes), false);
  assert.equal(matchesOwnedBranchPrefix("chore/standards-sync", prefixes), true);
  assert.equal(matchesOwnedBranchPrefix("chore/standards-sync/2026", prefixes), true);
  assert.equal(matchesOwnedBranchPrefix("chore/standards-sync-unrelated", prefixes), false);
  assert.equal(matchesOwnedBranchPrefix("feat/something", prefixes), false);
  assert.equal(matchesOwnedBranchPrefix("", prefixes), false);
});
