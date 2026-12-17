// test-scope: .github/capabilities/merge-queue/run-classify-ejection.ts .github/capabilities/merge-queue/classify-ejection.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/queue-ref.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/lib/github-client.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml .github/actions/check-trusted-trigger/fixtures/trusted-actors.json
import assert from "node:assert/strict";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import type { MergeQueueSnapshotReader, PullRequestQueueRecord } from "./github-queue-reader.ts";
import {
  buildUnblockOptionsJson,
  evaluateMergeGroupEjectionCli,
  loadTrustedActorIdSet,
  runClassifyEjectionCli,
} from "./run-classify-ejection.ts";

const PIPELINE_YAML_PATH = fileURLToPath(
  new URL("../../../docs/conventions/pr-pipeline.yaml", import.meta.url),
);
const TRUSTED_ACTORS_PATH = fileURLToPath(
  new URL("../../actions/check-trusted-trigger/fixtures/trusted-actors.json", import.meta.url),
);

const BASE_SHA = "1111111111111111111111111111111111111111";
const HEAD_SHA = "2222222222222222222222222222222222222222";
const MERGE_GROUP_SHA = "3333333333333333333333333333333333333333";
const REPO = "melodic-software/claude-code-plugins";

function makePr(overrides: Partial<PullRequestQueueRecord> = {}): PullRequestQueueRecord {
  return Object.freeze({
    id: "PR_1",
    number: 22430,
    state: "OPEN",
    isDraft: false,
    isCrossRepository: false,
    isInMergeQueue: false,
    headRefName: "feat/sample",
    headRefOid: HEAD_SHA,
    baseRefName: "main",
    baseRefOid: BASE_SHA,
    headRepositoryFullName: REPO,
    baseRepositoryFullName: REPO,
    mergeable: "MERGEABLE",
    mergeStateStatus: "CLEAN",
    createdAt: "2026-12-17T00:00:00Z",
    updatedAt: "2026-12-17T01:00:00Z",
    author: Object.freeze({ databaseId: 153232337, login: "kyle-sexton", type: "User" }),
    labels: Object.freeze([]),
    labelsTruncated: false,
    files: Object.freeze(["plugins/example/README.md"]),
    filesTruncated: false,
    removalEvents: Object.freeze([
      Object.freeze({
        reason: "failed_checks",
        beforeCommitOid: HEAD_SHA,
        createdAt: "2026-12-17T01:05:00Z",
      }),
    ]),
    addedEvents: Object.freeze([]),
    ...overrides,
  });
}

function makeReader(
  pr: PullRequestQueueRecord | null,
  failedJobs: readonly { readonly name: string; readonly conclusion: string }[] = [
    { name: "Test Node", conclusion: "failure" },
  ],
): MergeQueueSnapshotReader {
  return Object.freeze({
    async readPullRequestQueueState() {
      return pr;
    },
    async readWorkflowRunJobs() {
      return Object.freeze({
        totalCount: failedJobs.length,
        jobs: failedJobs,
        failedJobs,
        truncated: false,
      });
    },
    async readCommitCheckRuns() {
      return Object.freeze([]);
    },
    async listOpenPullRequestsWithQueueState() {
      return Object.freeze([]);
    },
  });
}

test("classifies actionable regular-PR merge_group failure as unblock with complete optionsJson", async () => {
  const stdout: string[] = [];
  const code = await runClassifyEjectionCli(
    {
      GITHUB_REPOSITORY: REPO,
      WR_RUN_ID: "50079927212",
      WR_EVENT: "merge_group",
      WR_CONCLUSION: "failure",
      WR_HEAD_BRANCH: `gh-readonly-queue/main/pr-22430-${BASE_SHA}`,
      WR_HEAD_SHA: MERGE_GROUP_SHA,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
    },
    {
      reader: makeReader(makePr()),
      writeStdout: (text) => stdout.push(text),
    },
  );
  assert.equal(code, 0);
  const parsed = JSON.parse(stdout.join("")) as {
    decision: { kind: string; prNumber: number };
    optionsJson: string;
  };
  assert.equal(parsed.decision.kind, "unblock");
  assert.equal(parsed.decision.prNumber, 22430);
  assert.deepEqual(JSON.parse(parsed.optionsJson), {
    "failed-run-id": "50079927212",
    "failed-head-sha": MERGE_GROUP_SHA,
    "trigger-event": "merge_group",
    "merge-group-base-sha": BASE_SHA,
    "stale-base-sync": "merge",
    "conflict-action": "escalate",
  });
});

test("routes incident #22430 release/plugins ejection to route-release-blocker with empty optionsJson", async () => {
  const result = await evaluateMergeGroupEjectionCli(
    {
      GITHUB_REPOSITORY: REPO,
      WR_RUN_ID: "50079927212",
      WR_EVENT: "merge_group",
      WR_CONCLUSION: "failure",
      WR_HEAD_BRANCH: `gh-readonly-queue/main/pr-22430-${BASE_SHA}`,
      WR_HEAD_SHA: MERGE_GROUP_SHA,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTORS_FILE: TRUSTED_ACTORS_PATH,
    },
    {
      reader: makeReader(
        makePr({
          headRefName: "release/plugins",
          author: Object.freeze({ databaseId: 337859524, login: "melodic-release[bot]", type: "Bot" }),
        }),
      ),
    },
  );
  assert.equal(result.decision.kind, "route-release-blocker");
  assert.equal(result.optionsJson, "");
  assert.equal(buildUnblockOptionsJson(result.decision), "");
});

test("escalates regular PR touching protected workflow files and rejects fork repository mismatch", async () => {
  const escalated = await evaluateMergeGroupEjectionCli(
    {
      GITHUB_REPOSITORY: REPO,
      WR_RUN_ID: "50079927212",
      WR_EVENT: "merge_group",
      WR_CONCLUSION: "failure",
      WR_HEAD_BRANCH: `gh-readonly-queue/main/pr-22430-${BASE_SHA}`,
      WR_HEAD_SHA: MERGE_GROUP_SHA,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
    },
    {
      reader: makeReader(makePr({ files: Object.freeze([".github/workflows/ci.yml"]) })),
    },
  );
  assert.equal(escalated.decision.kind, "escalate");
  if (escalated.decision.kind === "escalate") {
    assert.equal(escalated.decision.reason, "protected-files");
  }

  const forkIgnored = await evaluateMergeGroupEjectionCli(
    {
      GITHUB_REPOSITORY: REPO,
      WR_RUN_ID: "50079927212",
      WR_EVENT: "merge_group",
      WR_CONCLUSION: "failure",
      WR_HEAD_BRANCH: `gh-readonly-queue/main/pr-22430-${BASE_SHA}`,
      WR_HEAD_SHA: MERGE_GROUP_SHA,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
    },
    {
      reader: makeReader(makePr({ headRepositoryFullName: "outsider/claude-code-plugins" })),
    },
  );
  assert.equal(forkIgnored.decision.kind, "ignore");
  if (forkIgnored.decision.kind === "ignore") {
    assert.equal(forkIgnored.decision.reason, "pr-is-fork");
  }
});

test("fast-paths invalid queue refs, non-failure conclusions, and non-merge-group events without API calls", async () => {
  let called = false;
  const failReader: MergeQueueSnapshotReader = {
    async readPullRequestQueueState() {
      called = true;
      return null;
    },
    async readWorkflowRunJobs() {
      called = true;
      throw new Error("should not be called");
    },
    async readCommitCheckRuns() {
      called = true;
      return [];
    },
    async listOpenPullRequestsWithQueueState() {
      called = true;
      return [];
    },
  };

  const r1 = await evaluateMergeGroupEjectionCli(
    { WR_EVENT: "pull_request", WR_CONCLUSION: "failure", WR_HEAD_BRANCH: "feat/x" },
    { reader: failReader },
  );
  const r2 = await evaluateMergeGroupEjectionCli(
    { WR_EVENT: "merge_group", WR_CONCLUSION: "success", WR_HEAD_BRANCH: `gh-readonly-queue/main/pr-1-${BASE_SHA}` },
    { reader: failReader },
  );
  const r3 = await evaluateMergeGroupEjectionCli(
    { WR_EVENT: "merge_group", WR_CONCLUSION: "failure", WR_HEAD_BRANCH: "main" },
    { reader: failReader },
  );
  assert.equal(called, false);
  assert.equal(r1.decision.kind, "ignore");
  assert.equal(r2.decision.kind, "ignore");
  assert.equal(r3.decision.kind, "ignore");

  const ids = loadTrustedActorIdSet({ TRUSTED_ACTORS_FILE: TRUSTED_ACTORS_PATH });
  assert.ok(ids.size > 0);
});
