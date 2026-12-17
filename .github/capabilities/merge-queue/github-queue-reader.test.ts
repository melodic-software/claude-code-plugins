// test-scope: .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/capabilities/merge-queue/fixtures/pr-22430-queue-state.json .github/capabilities/merge-queue/fixtures/run-50079927212-jobs.json .github/capabilities/merge-queue/fixtures/commit-4c46c12-check-runs.json
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { parse as parseGraphQL } from "graphql";

import type { GitHubClient } from "./github-queue-reader.ts";
import { createGitHubQueueReader, splitRepository } from "./github-queue-reader.ts";

const PR_QUEUE_STATE_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/pr-22430-queue-state.json", import.meta.url), "utf8"),
) as {
  data: {
    repository: {
      pullRequest: {
        id: string;
        number: number;
        headRefOid: string;
        baseRefOid: string;
        files: { nodes: { path: string }[] };
        timelineItems: { nodes: { __typename: string; beforeCommit?: { oid: string } }[] };
      };
    };
  };
};

const RUN_JOBS_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/run-50079927212-jobs.json", import.meta.url), "utf8"),
) as {
  total_count: number;
  jobs: { name: string; conclusion: string | null }[];
};

const COMMIT_CHECK_RUNS_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/commit-4c46c12-check-runs.json", import.meta.url), "utf8"),
) as {
  total_count: number;
  check_runs: {
    name: string;
    status: string;
    conclusion: string | null;
    details_url: string | null;
  }[];
};

const CAPTURED_PR = PR_QUEUE_STATE_FIXTURE.data.repository.pullRequest;
const CAPTURED_REMOVAL_OID = "4c46c12fcc0afde795976b7305b1f520a7ae2d23";

test("splitRepository validates owner/name format", () => {
  assert.deepEqual(splitRepository("melodic-software/claude-code-plugins"), [
    "melodic-software",
    "claude-code-plugins",
  ]);
  assert.throws(() => splitRepository("invalid"), /Invalid repository/u);
  assert.throws(() => splitRepository("a/b/c"), /Invalid repository/u);
});

test("readPullRequestQueueState normalizes live captured PR #22430 GraphQL payload and sends parseable GraphQL", async () => {
  const calls: { method: string; path: string; body: unknown }[] = [];
  const fakeClient: GitHubClient = async (method, path, body) => {
    calls.push({ method, path, body });
    return structuredClone(PR_QUEUE_STATE_FIXTURE);
  };

  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: fakeClient,
  });
  const pr = await reader.readPullRequestQueueState(CAPTURED_PR.number);
  assert.ok(pr);
  assert.equal(pr.id, CAPTURED_PR.id);
  assert.equal(pr.number, 22430);
  assert.equal(pr.state, "OPEN");
  assert.equal(pr.isDraft, false);
  assert.equal(pr.isCrossRepository, false);
  assert.equal(pr.isInMergeQueue, false);
  assert.equal(pr.headRefName, "release/plugins");
  assert.equal(pr.headRefOid, CAPTURED_PR.headRefOid);
  assert.equal(pr.baseRefName, "main");
  assert.equal(pr.baseRefOid, CAPTURED_PR.baseRefOid);
  assert.equal(pr.author?.login, "melodic-release[bot]");
  assert.equal(pr.author?.databaseId, 337859524);
  assert.equal(pr.author?.type, "Bot");
  assert.deepEqual(pr.labels, []);
  assert.equal(pr.labelsTruncated, false);
  assert.equal(pr.files.length, 9);
  assert.equal(pr.filesTruncated, false);
  assert.ok(pr.files.includes("plugins/harness-ops/.claude-plugin/plugin.json"));
  assert.equal(pr.removalEvents.length, 13);
  assert.deepEqual(pr.removalEvents.at(-1), {
    reason: "failed_checks",
    beforeCommitOid: CAPTURED_REMOVAL_OID,
    createdAt: "2026-12-17T18:35:17Z",
  });
  assert.equal(pr.addedEvents.length, 12);
  assert.deepEqual(pr.addedEvents.at(-1), {
    createdAt: "2026-12-17T18:26:22Z",
    enqueuerLogin: "melodic-release[bot]",
  });
  assert.equal(calls.length, 1);
  assert.equal(calls[0]?.path, "/graphql");
  const sentQuery = (calls[0]?.body as { query?: string } | undefined)?.query ?? "";
  assert.doesNotThrow(() => parseGraphQL(sentQuery));
});

test("readPullRequestQueueState returns null when PR is missing", async () => {
  const missingPayload = structuredClone(PR_QUEUE_STATE_FIXTURE) as {
    data: { repository: { pullRequest: unknown } };
  };
  missingPayload.data.repository.pullRequest = null;
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => missingPayload,
  });
  assert.equal(await reader.readPullRequestQueueState(999999), null);
});

test("readWorkflowRunJobs parses live captured run 50079927212 jobs, filters cancelled siblings, and paginates", async () => {
  const paths: string[] = [];
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (_method, path) => {
      paths.push(path);
      return structuredClone(RUN_JOBS_FIXTURE);
    },
  });

  const liveRes = await reader.readWorkflowRunJobs(50079927212, 1);
  assert.equal(
    paths[0],
    "/repos/melodic-software/claude-code-plugins/actions/runs/50079927212/attempts/1/jobs?per_page=100&page=1",
  );
  assert.equal(liveRes.totalCount, 34);
  assert.equal(liveRes.jobs.length, 30);
  assert.equal(liveRes.truncated, true);
  assert.deepEqual(liveRes.failedJobs, [
    { name: "Verify Test Scope / Verify Test Scope (1)", conclusion: "failure" },
  ]);

  const withCancelled = structuredClone(RUN_JOBS_FIXTURE);
  withCancelled.jobs[0] = { ...withCancelled.jobs[0], conclusion: "cancelled" };
  withCancelled.total_count = withCancelled.jobs.length;
  const cancelledReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => withCancelled,
  });
  const cancelledRes = await cancelledReader.readWorkflowRunJobs(50079927212);
  assert.equal(cancelledRes.truncated, false);
  assert.deepEqual(cancelledRes.failedJobs, [
    { name: "Verify Test Scope / Verify Test Scope (1)", conclusion: "failure" },
  ]);

  const multiPagePaths: string[] = [];
  const sampleJob = RUN_JOBS_FIXTURE.jobs[0];
  const pagedReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (_method, path) => {
      multiPagePaths.push(path);
      if (path.endsWith("&page=1")) {
        return {
          total_count: 101,
          jobs: Array.from({ length: 100 }, (_, i) => ({
            ...sampleJob,
            name: `${sampleJob.name} (${i})`,
            conclusion: "success",
          })),
        };
      }
      return {
        total_count: 101,
        jobs: [{ ...sampleJob, name: "Verify Test Scope / Page 2", conclusion: "timed_out" }],
      };
    },
  });
  const paged = await pagedReader.readWorkflowRunJobs(50079927212);
  assert.equal(multiPagePaths.length, 2);
  assert.equal(paged.truncated, false);
  assert.deepEqual(paged.failedJobs, [
    { name: "Verify Test Scope / Page 2", conclusion: "timed_out" },
  ]);
});

test("readCommitCheckRuns parses live captured commit 4c46c12 check-runs and listOpenPullRequestsWithQueueState sends parseable GraphQL", async () => {
  const queries: string[] = [];
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path, body) => {
      if (method === "GET" && path.includes("/check-runs")) {
        return structuredClone(COMMIT_CHECK_RUNS_FIXTURE);
      }
      const query = (body as { query?: string } | undefined)?.query ?? "";
      if (query) {
        queries.push(query);
      }
      return {
        data: {
          repository: {
            pullRequests: {
              nodes: [structuredClone(CAPTURED_PR)],
            },
          },
        },
      };
    },
  });

  const checks = await reader.readCommitCheckRuns(CAPTURED_REMOVAL_OID);
  assert.equal(checks.length, 30);
  const failed = checks.filter((entry) => entry.conclusion === "failure").map((entry) => entry.name);
  assert.deepEqual(failed, ["CI Status", "Verify Test Scope / Verify Test Scope (1)"]);
  assert.equal(
    checks[0]?.detailsUrl,
    "https://github.com/melodic-software/claude-code-plugins/actions/runs/50126065236/job/154565887018",
  );

  const prs = await reader.listOpenPullRequestsWithQueueState({
    headBranch: "release/plugins",
    baseBranch: "main",
  });
  assert.equal(prs.length, 1);
  assert.equal(prs[0]?.number, 22430);
  assert.equal(prs[0]?.headRefOid, CAPTURED_PR.headRefOid);
  assert.equal(queries.length, 1);
  assert.doesNotThrow(() => parseGraphQL(queries[0] ?? ""));
});

test("readCommitCheckRuns stops at total_count on exact page boundaries and listOpenPullRequestsWithQueueState clamps invalid limits", async () => {
  let checkRunCalls = 0;
  let observedLimit: unknown = null;
  const sampleRun = COMMIT_CHECK_RUNS_FIXTURE.check_runs[0];
  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (method, path, body) => {
      if (method === "GET" && path.includes("/check-runs")) {
        checkRunCalls += 1;
        return {
          total_count: 100,
          check_runs: Array.from({ length: 100 }, (_, i) => ({
            ...sampleRun,
            name: `${sampleRun.name} (${i})`,
            conclusion: "success",
            details_url: null,
          })),
        };
      }
      observedLimit = (body as { variables?: { limit?: unknown } } | undefined)?.variables?.limit;
      return { data: { repository: { pullRequests: { nodes: [] } } } };
    },
  });

  const checks = await reader.readCommitCheckRuns(CAPTURED_REMOVAL_OID);
  assert.equal(checks.length, 100);
  assert.equal(checkRunCalls, 1);

  await reader.listOpenPullRequestsWithQueueState({ limit: Number.NaN });
  assert.equal(observedLimit, 50);
  await reader.listOpenPullRequestsWithQueueState({ limit: 12.9 });
  assert.equal(observedLimit, 12);
});
