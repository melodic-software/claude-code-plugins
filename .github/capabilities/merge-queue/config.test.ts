// test-scope: .github/capabilities/merge-queue/config.ts lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml docs/conventions/pr-pipeline/pr-pipeline.schema.json
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  DEFAULT_MERGE_QUEUE_POLICY,
  loadMergeQueuePolicyFile,
  loadPipelineMergeQueueConfig,
  matchesOwnedBranchPrefix,
} from "./config.ts";

function findRepoRoot(startUrl: string): string {
  let dir = dirname(fileURLToPath(startUrl));
  while (true) {
    if (existsSync(join(dir, "docs", "conventions", "pr-pipeline.yaml")) || existsSync(join(dir, ".git"))) {
      return dir;
    }
    const parent = dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const REPO_ROOT = findRepoRoot(import.meta.url);
const PIPELINE_YAML_PATH = join(REPO_ROOT, "docs", "conventions", "pr-pipeline.yaml");
const SCHEMA_JSON_PATH = join(
  REPO_ROOT,
  "docs",
  "conventions",
  "pr-pipeline",
  "pr-pipeline.schema.json",
);

function withTempYaml<T>(yamlText: string, fn: (filePath: string) => T): T {
  const dir = mkdtempSync(join(tmpdir(), "mq-config-"));
  try {
    const filePath = join(dir, "pr-pipeline.yaml");
    writeFileSync(filePath, yamlText, "utf8");
    return fn(filePath);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("omitted merge-queue section produces deeply immutable safe defaults", () => {
  const policy = withTempYaml("version: 2\n", (file) => loadMergeQueuePolicyFile(file));
  assert.deepEqual(policy, DEFAULT_MERGE_QUEUE_POLICY);
  assert.equal(policy.unblock.escalationLabel, "needs-session");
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
  assert.equal(policy.unblock.escalationLabel, "needs-session");
  assert.equal(typeof loaded.issueFieldIds.workStatusFieldId, "number");
  assert.ok((loaded.issueFieldIds.workStatusFieldId ?? 0) > 0);
  assert.ok(loaded.selfMergingAppIds.length >= 1);

  const schema = JSON.parse(readFileSync(SCHEMA_JSON_PATH, "utf8")) as {
    $defs: {
      "merge-queue": {
        properties: {
          "actionable-removal-reasons"?: { default?: unknown };
          "owned-branch-prefixes"?: { default?: unknown };
          unblock?: { properties?: Record<string, { default?: unknown }> };
        };
      };
    };
  };
  const mqSchema = schema.$defs["merge-queue"].properties;
  assert.deepEqual(policy.actionableRemovalReasons, mqSchema["actionable-removal-reasons"]?.default);
  assert.deepEqual(policy.ownedBranchPrefixes, mqSchema["owned-branch-prefixes"]?.default);
  assert.equal(
    policy.unblock.escalationLabel,
    mqSchema.unblock?.properties?.["escalation-label"]?.default,
  );
});

test("loadPipelineMergeQueueConfig extracts valid issueFieldIds and selfMergingAppIds and ignores malformed entries", () => {
  const loaded = withTempYaml(
    `
version: 2
models:
  issue-status:
    field-id: 111222
  issue-priority:
    field-id: 333444
adoption:
  self-merging-apps: [101, 202, 101]
`,
    (file) => loadPipelineMergeQueueConfig(file),
  );
  assert.deepEqual(loaded.issueFieldIds, { workStatusFieldId: 111222, priorityFieldId: 333444 });
  assert.deepEqual(loaded.selfMergingAppIds, [101, 202]);

  const malformed = withTempYaml(
    `
version: 2
models:
  issue-status:
    field-id: -1
adoption:
  self-merging-apps: ["bad", 0, 7]
`,
    (file) => loadPipelineMergeQueueConfig(file),
  );
  assert.deepEqual(malformed.issueFieldIds, {
    workStatusFieldId: undefined,
    priorityFieldId: undefined,
  });
  assert.deepEqual(malformed.selfMergingAppIds, [7]);
});

test("partial overrides merge cleanly with defaults including configurable escalation-label and synced-copy branch composition", () => {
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
    escalation-label: needs-human
  release-circuit-breaker:
    trip-after-ejections: 4
    blocker-issue:
      bypass-label: ""
  watchdog:
    stranded-pr-grace-minutes: 90
`;
  const policy = withTempYaml(yaml, (file) => loadMergeQueuePolicyFile(file));
  assert.equal(policy.unblock.staleBaseSync, "none");
  assert.equal(policy.unblock.conflictAction, "resolve");
  assert.equal(policy.unblock.escalationLabel, "needs-human");
  assert.equal(policy.unblock.enabled, true);
  assert.equal(policy.releaseCircuitBreaker.tripAfterEjections, 4);
  assert.equal(policy.releaseCircuitBreaker.maxRebuildsPerBase, 1);
  assert.equal(policy.releaseCircuitBreaker.blockerIssue.bypassLabel, "");
  assert.equal(policy.watchdog.strandedPrGraceMinutes, 90);
  assert.equal(policy.watchdog.releasePrMaxAgeHours, 16);
  assert.equal(policy.ownedBranchPrefixes.includes("chore/custom-sync"), true);

  const emptyLabelPolicy = withTempYaml(
    `
version: 2
merge-queue:
  unblock:
    escalation-label: ""
`,
    (file) => loadMergeQueuePolicyFile(file),
  );
  assert.equal(emptyLabelPolicy.unblock.escalationLabel, "");
});

test("rejects invalid types, out-of-range thresholds, unknown enums, duplicates, unknown keys, and malformed YAML", () => {
  const invalidYaml = `
version: 2
merge-queue:
  unknown-root: true
  actionable-removal-reasons:
    - failed_checks
    - FAILED_CHECKS
    - ""
  unblock:
    enabled: "yes"
    stale-base-sync: rebase
    conflict-action: auto
    protected-file-action: delete
    escalation-label: 123
    extra-key: 1
  release-circuit-breaker:
    max-rebuilds-per-base: -1
    trip-after-ejections: 0
    trip-after-same-check-failures: 99
    blocker-issue:
      priority: urgent
      work-status: "Not Kebab"
  watchdog:
    release-pr-max-age-hours: 0
    stranded-pr-grace-minutes: 9999
`;
  let caught: Error | null = null;
  try {
    withTempYaml(invalidYaml, (file) => loadMergeQueuePolicyFile(file));
  } catch (error) {
    caught = error instanceof Error ? error : new Error(String(error));
  }
  assert.ok(caught);
  assert.equal(caught.name, "MergeQueueConfigError");
  for (const token of [
    "unknown-root",
    "duplicate item",
    "stale-base-sync",
    "conflict-action",
    "protected-file-action",
    "escalation-label",
    "trip-after-ejections",
    "priority",
    "work-status",
    "stranded-pr-grace-minutes",
  ]) {
    assert.ok(caught.message.includes(token), `expected error to mention ${token}`);
  }

  assert.throws(
    () => withTempYaml("version: 2\nmerge-queue: not-an-object\n", (file) => loadMergeQueuePolicyFile(file)),
    { name: "MergeQueueConfigError" },
  );
  assert.throws(
    () => withTempYaml("bad: [unclosed", (file) => loadMergeQueuePolicyFile(file)),
    { name: "MergeQueueConfigError" },
  );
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
