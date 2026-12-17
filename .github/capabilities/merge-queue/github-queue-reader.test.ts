// test-scope: .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import { parse as parseGraphQL } from "graphql";

import type { GitHubClient } from "./github-queue-reader.ts";
import {
  LIST_OPEN_PRS_QUEUE_STATE_QUERY,
  PULL_REQUEST_QUEUE_STATE_QUERY,
  createGitHubQueueReader,
  splitRepository,
} from "./github-queue-reader.ts";

const HEAD_SHA = "4e3f2a1b0c9d8e7f6a5b4c3d2e1f0a9b8c7d6e5f";
const BASE_SHA = "1111111111111111111111111111111111111111";

test("GraphQL queries parse cleanly with graphql parser", () => {
  assert.doesNotThrow(() => parseGraphQL(PULL_REQUEST_QUEUE_STATE_QUERY));
  assert.doesNotThrow(() => parseGraphQL(LIST_OPEN_PRS_QUEUE_STATE_QUERY));
});

test("splitRepository validates owner/name format", () => {
  assert.deepEqual(splitRepository("melodic-software/claude-code-plugins"), [
    "melodic-software",
    "claude-code-plugins",
  ]);
  assert.throws(() => splitRepository("invalid"), /Invalid repository/u);
  assert.throws(() => splitRepository("a/b/c"), /Invalid repository/u);
});

test("readPullRequestQueueState normalizes bot author, labels, files, and merge-queue timeline events", async () => {
  const calls: { method: string; path: string; body: unknown }[] = [];
  const fakeClient: GitHubClient = async (method, path, body) => {
    calls.push({ method, path, body });
    return {
      data: {
        repository: {
          pullRequest: {
            id: "PR_kwDO_22430",
            number: 22430,
            state: "OPEN",
            isDraft: false,
            isCrossRepository: false,
            isInMergeQueue: false,
            headRefName: "release/plugins",
            headRefOid: HEAD_SHA,
            baseRefName: "main",
            baseRefOid: BASE_SHA,
            mergeable: "MERGEABLE",
            mergeStateStatus: "CLEAN",
            createdAt: "2026-12-17T06:00:00Z",
            updatedAt: "2026-12-17T08:00:00Z",
            headRepository: { nameWithOwner: "melodic-software/claude-code-plugins" },
            baseRepository: { nameWithOwner: "melodic-software/claude-code-plugins" },
            author: { __typename: "Bot", login: "melodic-release", databaseId: 337859524 },
            labels: { pageInfo: { hasNextPage: false }, nodes: [{ name: "release" }] },
            files: {
              pageInfo: { hasNextPage: false },
              nodes: [{ path: ".claude-plugin/marketplace.json" }],
            },
            timelineItems: {
              nodes: [
                {
                  __typename: "AddedToMergeQueueEvent",
                  createdAt: "2026-12-17T07:50:00Z",
                  actor: { __typename: "Bot", login: "melodic-release" },
                  enqueuer: null,
                },
                {
                  __typename: "RemovedFromMergeQueueEvent",
                  reason: "failed_checks",
                  createdAt: "2026-12-17T08:15:00Z",
                  beforeCommit: { oid: HEAD_SHA },
                },
              ],
            },
          },
        },
      },
    };
  };

  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: fakeClient,
  });
  const pr = await reader.readPullRequestQueueState(22430);
  assert.ok(pr);
  assert.equal(pr.number, 22430);
  assert.equal(pr.isInMergeQueue, false);
  assert.equal(pr.author?.login, "melodic-release[bot]");
  assert.equal(pr.author?.databaseId, 337859524);
  assert.deepEqual(pr.labels, ["release"]);
  assert.deepEqual(pr.files, [".claude-plugin/marketplace.json"]);
  assert.deepEqual(pr.removalEvents, [
    { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T08:15:00Z" },
  ]);
  assert.deepEqual(pr.addedEvents, [
    { createdAt: "2026-12-17T07:50:00Z", enqueuerLogin: "melodic-release[bot]" },
  ]);
  assert.equal(calls.length, 1);
  assert.equal(calls[0]?.path, "/graphql");
});

test("readPullRequestQueueState returns null when PR is missing", async () => {
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => ({ data: { repository: { pullRequest: null } } }),
  });
  assert.equal(await reader.readPullRequestQueueState(999999), null);
});

test("readWorkflowRunJobs filters failure conclusions (excluding cancelled), paginates, and tracks truncation", async () => {
  const paths: string[] = [];
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (_method, path) => {
      paths.push(path);
      return {
        total_count: 3,
        jobs: [
          { name: "Select Tests", conclusion: "success" },
          { name: "Cancelled Sibling", conclusion: "cancelled" },
          { name: "Check Plugins", conclusion: "failure" },
        ],
      };
    },
  });

  const res = await reader.readWorkflowRunJobs(50079927212, 2);
  assert.equal(
    paths[0],
    "/repos/melodic-software/claude-code-plugins/actions/runs/50079927212/attempts/2/jobs?per_page=100&page=1",
  );
  assert.equal(res.totalCount, 3);
  assert.equal(res.truncated, false);
  assert.equal(res.jobs.length, 3);
  assert.deepEqual(res.failedJobs, [{ name: "Check Plugins", conclusion: "failure" }]);

  const multiPagePaths: string[] = [];
  const pagedReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (_method, path) => {
      multiPagePaths.push(path);
      if (path.endsWith("&page=1")) {
        return {
          total_count: 101,
          jobs: Array.from({ length: 100 }, (_, i) => ({
            name: `Job ${i}`,
            conclusion: "success",
          })),
        };
      }
      return {
        total_count: 101,
        jobs: [{ name: "Page 2 Failure", conclusion: "timed_out" }],
      };
    },
  });
  const paged = await pagedReader.readWorkflowRunJobs(50079927212);
  assert.equal(multiPagePaths.length, 2);
  assert.equal(paged.truncated, false);
  assert.deepEqual(paged.failedJobs, [{ name: "Page 2 Failure", conclusion: "timed_out" }]);
});

test("readCommitCheckRuns and listOpenPullRequestsWithQueueState normalize results", async () => {
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path) => {
      if (method === "GET" && path.includes("/check-runs")) {
        return {
          check_runs: [
            {
              name: "CI Status",
              status: "completed",
              conclusion: "success",
              details_url: "https://github.com/run/1",
            },
          ],
        };
      }
      return {
        data: {
          repository: {
            pullRequests: {
              nodes: [
                {
                  id: "PR_1",
                  number: 22430,
                  state: "OPEN",
                  isDraft: false,
                  isCrossRepository: false,
                  isInMergeQueue: false,
                  headRefName: "release/plugins",
                  headRefOid: HEAD_SHA,
                  baseRefName: "main",
                  baseRefOid: BASE_SHA,
                  labels: { pageInfo: { hasNextPage: false }, nodes: [] },
                  files: { pageInfo: { hasNextPage: false }, nodes: [] },
                  timelineItems: { nodes: [] },
                },
              ],
            },
          },
        },
      };
    },
  });

  const checks = await reader.readCommitCheckRuns(HEAD_SHA);
  assert.deepEqual(checks, [
    {
      name: "CI Status",
      status: "completed",
      conclusion: "success",
      detailsUrl: "https://github.com/run/1",
    },
  ]);

  const prs = await reader.listOpenPullRequestsWithQueueState({
    headBranch: "release/plugins",
    baseBranch: "main",
  });
  assert.equal(prs.length, 1);
  assert.equal(prs[0]?.number, 22430);
});

test("readCommitCheckRuns stops at total_count on exact page boundaries and listOpenPullRequestsWithQueueState clamps invalid limits", async () => {
  let checkRunCalls = 0;
  let observedLimit: unknown = null;
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path, body) => {
      if (method === "GET" && path.includes("/check-runs")) {
        checkRunCalls += 1;
        return {
          total_count: 100,
          check_runs: Array.from({ length: 100 }, (_, i) => ({
            name: `Check ${i}`,
            status: "completed",
            conclusion: "success",
            details_url: null,
          })),
        };
      }
      observedLimit = (body as { variables?: { limit?: unknown } })?.variables?.limit;
      return { data: { repository: { pullRequests: { nodes: [] } } } };
    },
  });

  const checks = await reader.readCommitCheckRuns(HEAD_SHA);
  assert.equal(checks.length, 100);
  assert.equal(checkRunCalls, 1);

  await reader.listOpenPullRequestsWithQueueState({ limit: Number.NaN });
  assert.equal(observedLimit, 50);
  await reader.listOpenPullRequestsWithQueueState({ limit: 12.9 });
  assert.equal(observedLimit, 12);
});
