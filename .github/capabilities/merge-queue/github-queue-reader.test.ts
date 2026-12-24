// test-scope: .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/capabilities/merge-queue/fixtures/pr-22430-queue-state.json .github/capabilities/merge-queue/fixtures/pr-22779-queue-state-page-1.json .github/capabilities/merge-queue/fixtures/pr-22779-files-page-2.json .github/capabilities/merge-queue/fixtures/run-50079927212-jobs.json .github/capabilities/merge-queue/fixtures/commit-4c46c12-check-runs.json .github/capabilities/merge-queue/config.ts lib/yaml-subset.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/actions/log-api-budget/rate-guard.mjs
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

const PR_22779_PAGE_1_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/pr-22779-queue-state-page-1.json", import.meta.url), "utf8"),
) as {
  data: {
    repository: {
      pullRequest: {
        number: number;
        files: {
          pageInfo: { hasNextPage: boolean; endCursor: string | null };
          nodes: { path: string }[];
        };
      };
    };
  };
};

const PR_22779_PAGE_2_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/pr-22779-files-page-2.json", import.meta.url), "utf8"),
) as {
  data: {
    repository: {
      pullRequest: {
        files: {
          pageInfo: { hasNextPage: boolean; endCursor: string | null };
          nodes: { path: string }[];
        };
      };
    };
  };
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
  assert.ok(sentQuery.includes("files(first: 100)"));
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
  assert.ok(withCancelled.jobs[0]);
  withCancelled.jobs[0].conclusion = "cancelled";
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
  assert.ok(sampleJob);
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
      const listPr = structuredClone(CAPTURED_PR) as Record<string, unknown>;
      delete listPr.files;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: false, endCursor: null },
              nodes: [listPr],
            },
          },
        },
      };
    },
  });

  const checks = await reader.readCommitCheckRuns(CAPTURED_REMOVAL_OID);
  assert.equal(checks.length, 30);
  const failed = checks
    .filter((entry) => entry.conclusion === "failure")
    .map((entry) => entry.name);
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
  assert.deepEqual(prs[0]?.files, []);
  assert.equal(prs[0]?.filesTruncated, false);
  assert.equal(queries.length, 1);
  assert.doesNotThrow(() => parseGraphQL(queries[0] ?? ""));
  assert.equal(queries[0]?.includes("files("), false);
  assert.ok(queries[0]?.includes("labels(first: 25)"));
  assert.ok(queries[0]?.includes("timelineItems(last: 15,"));
});

test("readCommitCheckRuns stops at total_count on exact page boundaries and listOpenPullRequestsWithQueueState clamps invalid limits", async () => {
  let checkRunCalls = 0;
  let observedFirst: unknown = null;
  const sampleRun = COMMIT_CHECK_RUNS_FIXTURE.check_runs[0];
  assert.ok(sampleRun);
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
      observedFirst = (body as { variables?: { first?: unknown } } | undefined)?.variables?.first;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: false, endCursor: null },
              nodes: [],
            },
          },
        },
      };
    },
  });

  const checks = await reader.readCommitCheckRuns(CAPTURED_REMOVAL_OID);
  assert.equal(checks.length, 100);
  assert.equal(checkRunCalls, 1);

  await reader.listOpenPullRequestsWithQueueState({ limit: Number.NaN });
  assert.equal(observedFirst, 20);
  await reader.listOpenPullRequestsWithQueueState({ limit: 12.9 });
  assert.equal(observedFirst, 12);
  await reader.listOpenPullRequestsWithQueueState({ limit: 0 });
  assert.equal(observedFirst, 1);
});

function makeRawListPrNode(prNumber: number): Record<string, unknown> {
  const clone = structuredClone(CAPTURED_PR) as Record<string, unknown>;
  delete clone.files;
  return {
    ...clone,
    id: `PR_${prNumber}`,
    number: prNumber,
    headRefName: `feat/pr-${prNumber}`,
  };
}

test("listOpenPullRequestsWithQueueState cursor-paginates across multiple pages and enforces limit", async () => {
  const calls: {
    query: string;
    first: number;
    after: string | null;
    baseRefName: string | null;
    headRefName: string | null;
  }[] = [];
  const allPrs = Array.from({ length: 60 }, (_, index) => makeRawListPrNode(1000 + index));

  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (_method, _path, body) => {
      const payload = body as {
        query?: string;
        variables?: {
          first?: number;
          after?: string | null;
          baseRefName?: string | null;
          headRefName?: string | null;
        };
      };
      const first = payload.variables?.first ?? 0;
      const after = payload.variables?.after ?? null;
      calls.push({
        query: payload.query ?? "",
        first,
        after,
        baseRefName: payload.variables?.baseRefName ?? null,
        headRefName: payload.variables?.headRefName ?? null,
      });

      const startIndex = after === null ? 0 : Number(after.replace("cursor-", ""));
      const slice = allPrs.slice(startIndex, startIndex + first);
      const nextIndex = startIndex + slice.length;
      const hasNextPage = nextIndex < allPrs.length;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: {
                hasNextPage,
                endCursor: hasNextPage ? `cursor-${nextIndex}` : null,
              },
              nodes: slice,
            },
          },
        },
      };
    },
  });

  const prs = await reader.listOpenPullRequestsWithQueueState({ baseBranch: "main", limit: 45 });
  assert.equal(prs.length, 45);
  assert.equal(prs[0]?.number, 1000);
  assert.equal(prs[44]?.number, 1044);
  assert.equal(calls.length, 3);
  assert.deepEqual(
    calls.map((call) => call.first),
    [20, 20, 5],
  );
  assert.deepEqual(
    calls.map((call) => call.after),
    [null, "cursor-20", "cursor-40"],
  );
  for (const call of calls) {
    assert.ok(call.first <= 20);
    assert.equal(call.baseRefName, "main");
    assert.equal(call.headRefName, null);
    assert.equal(call.query.includes("files("), false);
    assert.doesNotThrow(() => parseGraphQL(call.query));
  }
  for (const pr of prs) {
    assert.deepEqual(pr.files, []);
    assert.equal(pr.filesTruncated, false);
  }

  calls.length = 0;
  const defaultLimitPrs = await reader.listOpenPullRequestsWithQueueState({ limit: Number.NaN });
  assert.equal(defaultLimitPrs.length, 50);
  assert.deepEqual(
    calls.map((call) => call.first),
    [20, 20, 10],
  );
});

test("listOpenPullRequestsWithQueueState stops on missing cursor, repeated cursor, or null-only batch", async () => {
  let missingCursorCalls = 0;
  const missingCursorReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      missingCursorCalls += 1;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: true, endCursor: null },
              nodes: [makeRawListPrNode(2001)],
            },
          },
        },
      };
    },
  });
  const missingCursorPrs = await missingCursorReader.listOpenPullRequestsWithQueueState({
    limit: 50,
  });
  assert.equal(missingCursorCalls, 1);
  assert.equal(missingCursorPrs.length, 1);

  let repeatedCursorCalls = 0;
  const repeatedCursorReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      repeatedCursorCalls += 1;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: true, endCursor: "stuck-cursor" },
              nodes: [makeRawListPrNode(3000 + repeatedCursorCalls)],
            },
          },
        },
      };
    },
  });
  const repeatedCursorPrs = await repeatedCursorReader.listOpenPullRequestsWithQueueState({
    limit: 50,
  });
  assert.equal(repeatedCursorCalls, 2);
  assert.equal(repeatedCursorPrs.length, 2);

  let nullBatchCalls = 0;
  const nullBatchReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      nullBatchCalls += 1;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: true, endCursor: `cursor-${nullBatchCalls}` },
              nodes: [null, null],
            },
          },
        },
      };
    },
  });
  const nullBatchPrs = await nullBatchReader.listOpenPullRequestsWithQueueState({ limit: 50 });
  assert.equal(nullBatchCalls, 1);
  assert.equal(nullBatchPrs.length, 0);
});

test("listOpenPullRequestsWithQueueState deduplicates overlapping PRs across pages and caps maximum pages", async () => {
  let overlapCalls = 0;
  const overlapReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      overlapCalls += 1;
      if (overlapCalls === 1) {
        return {
          data: {
            repository: {
              pullRequests: {
                pageInfo: { hasNextPage: true, endCursor: "c1" },
                nodes: [
                  { ...makeRawListPrNode(4001), updatedAt: "2026-12-17T12:00:00Z" },
                  { ...makeRawListPrNode(4002), updatedAt: "2026-12-17T11:00:00Z" },
                ],
              },
            },
          },
        };
      }
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: false, endCursor: null },
              nodes: [
                { ...makeRawListPrNode(4002), updatedAt: "2026-12-17T10:00:00Z" },
                { ...makeRawListPrNode(4003), updatedAt: "2026-12-17T09:00:00Z" },
              ],
            },
          },
        },
      };
    },
  });
  const dedupedPrs = await overlapReader.listOpenPullRequestsWithQueueState({ limit: 25 });
  assert.equal(overlapCalls, 2);
  assert.deepEqual(
    dedupedPrs.map((pr) => pr.number),
    [4001, 4002, 4003],
  );
  assert.equal(dedupedPrs[1]?.updatedAt, "2026-12-17T11:00:00Z");

  let sparseCalls = 0;
  const sparseReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      sparseCalls += 1;
      return {
        data: {
          repository: {
            pullRequests: {
              pageInfo: { hasNextPage: true, endCursor: `sparse-${sparseCalls}` },
              nodes: [makeRawListPrNode(5000 + sparseCalls)],
            },
          },
        },
      };
    },
  });
  const cappedPrs = await sparseReader.listOpenPullRequestsWithQueueState({ limit: 100 });
  assert.equal(sparseCalls, 10);
  assert.equal(cappedPrs.length, 10);
});

function makePrWithFilesPage(
  paths: readonly string[],
  pageInfo: { readonly hasNextPage: boolean; readonly endCursor: string | null },
): Record<string, unknown> {
  const clone = structuredClone(PR_22779_PAGE_1_FIXTURE) as {
    data: { repository: { pullRequest: Record<string, unknown> } };
  };
  clone.data.repository.pullRequest.files = {
    pageInfo,
    nodes: paths.map((path) => ({ path })),
  };
  return clone;
}

function makeFollowUpFilesPage(
  paths: readonly string[],
  pageInfo: { readonly hasNextPage: boolean; readonly endCursor: string | null },
): Record<string, unknown> {
  const clone = structuredClone(PR_22779_PAGE_2_FIXTURE) as {
    data: { repository: { pullRequest: { files: Record<string, unknown> } } };
  };
  clone.data.repository.pullRequest.files = {
    pageInfo,
    nodes: paths.map((path) => ({ path })),
  };
  return clone;
}

test("readPullRequestQueueState paginates live captured 167-file PR #22779 across two GraphQL pages", async () => {
  const capturedPage1 = PR_22779_PAGE_1_FIXTURE.data.repository.pullRequest;
  const capturedPage2 = PR_22779_PAGE_2_FIXTURE.data.repository.pullRequest.files;
  const expectedPaths = [
    ...capturedPage1.files.nodes.map((node) => node.path),
    ...capturedPage2.nodes.map((node) => node.path),
  ];
  const calls: { query: string; variables: Record<string, unknown> }[] = [];

  const reader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async (_method, _path, body) => {
      const payload = body as { query?: string; variables?: Record<string, unknown> };
      const query = payload.query ?? "";
      const variables = payload.variables ?? {};
      calls.push({ query, variables });

      if (calls.length === 1) {
        return structuredClone(PR_22779_PAGE_1_FIXTURE);
      }
      assert.equal(variables.after, capturedPage1.files.pageInfo.endCursor);
      assert.equal(variables.number, capturedPage1.number);
      return structuredClone(PR_22779_PAGE_2_FIXTURE);
    },
  });

  const pr = await reader.readPullRequestQueueState(capturedPage1.number);
  assert.ok(pr);
  assert.equal(calls.length, 2);
  assert.equal(pr.number, 22779);
  assert.equal(pr.files.length, 167);
  assert.deepEqual(pr.files, expectedPaths);
  assert.equal(pr.filesTruncated, false);
  for (const call of calls) {
    assert.doesNotThrow(() => parseGraphQL(call.query));
  }
  assert.ok(calls[0]?.query.includes("endCursor"));
  assert.ok(calls[1]?.query.includes("files(first: 100, after: $after)"));
});

test("readPullRequestQueueState fails closed with filesTruncated on missing cursor, repeated cursor, or cap exceeded", async () => {
  let missingCursorCalls = 0;
  const missingCursorReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      missingCursorCalls += 1;
      return makePrWithFilesPage(["a.ts", "b.ts"], { hasNextPage: true, endCursor: null });
    },
  });
  const missingCursorPr = await missingCursorReader.readPullRequestQueueState(22779);
  assert.ok(missingCursorPr);
  assert.equal(missingCursorCalls, 1);
  assert.deepEqual(missingCursorPr.files, ["a.ts", "b.ts"]);
  assert.equal(missingCursorPr.filesTruncated, true);

  let cycleCalls = 0;
  const cycleReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      cycleCalls += 1;
      if (cycleCalls === 1) {
        return makePrWithFilesPage(["page-1.ts"], {
          hasNextPage: true,
          endCursor: "MTAw",
        });
      }
      return makeFollowUpFilesPage([`page-${cycleCalls}.ts`], {
        hasNextPage: true,
        endCursor: "MTAw",
      });
    },
  });
  const cyclePr = await cycleReader.readPullRequestQueueState(22779);
  assert.ok(cyclePr);
  assert.equal(cycleCalls, 2);
  assert.deepEqual(cyclePr.files, ["page-1.ts", "page-2.ts"]);
  assert.equal(cyclePr.filesTruncated, true);

  let capCalls = 0;
  const capReader = createGitHubQueueReader({
    repository: "melodic-software/claude-code-plugins",
    github: async () => {
      capCalls += 1;
      if (capCalls === 1) {
        return makePrWithFilesPage(["cap-1.ts"], { hasNextPage: true, endCursor: "cap-cursor-1" });
      }
      return makeFollowUpFilesPage([`cap-${capCalls}.ts`], {
        hasNextPage: true,
        endCursor: `cap-cursor-${capCalls}`,
      });
    },
  });
  const capPr = await capReader.readPullRequestQueueState(22779);
  assert.ok(capPr);
  assert.equal(capCalls, 30);
  assert.equal(capPr.files.length, 30);
  assert.equal(capPr.filesTruncated, true);
});
