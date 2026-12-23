// test-scope: .github/capabilities/merge-queue/run-watch-merge-queue.ts .github/capabilities/merge-queue/evaluate-queue-health.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/pr-escalation-publisher.ts .github/capabilities/merge-queue/run-classify-ejection.ts .github/capabilities/merge-queue/classify-ejection.ts .github/capabilities/merge-queue/queue-ref.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/fixtures/open-prs-queue-state-page.json .github/scripts/lib/github-client.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/scripts/lib/step-runtime.mjs .github/actions/log-api-budget/rate-guard.mjs .github/scripts/pr-pipeline/dependabot-policy.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml
import assert from "node:assert/strict";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import type { BlockerIssuePort } from "./blocker-issue-publisher.ts";
import { DEFAULT_MERGE_QUEUE_POLICY } from "./config.ts";
import type { MergeQueueSnapshotReader, PullRequestQueueRecord } from "./github-queue-reader.ts";
import { createGitHubQueueReader } from "./github-queue-reader.ts";
import type { PrEscalationPort } from "./pr-escalation-publisher.ts";
import {
  buildWatchdogHealthInput,
  findOldestActionableFragment,
  isActionableFragmentContent,
  runWatchMergeQueueCli,
} from "./run-watch-merge-queue.ts";

type PublishBlockerRequest = Parameters<BlockerIssuePort["publishBlocker"]>[0];
type CloseBlockerRequest = Parameters<BlockerIssuePort["closeResolvedBlocker"]>[0];
type EscalatePrRequest = Parameters<PrEscalationPort["escalatePr"]>[0];

function findRepoRoot(startUrl: string): string {
  let dir = path.dirname(fileURLToPath(startUrl));
  while (true) {
    if (
      existsSync(path.join(dir, "docs", "conventions", "pr-pipeline.yaml")) ||
      existsSync(path.join(dir, ".git"))
    ) {
      return dir;
    }
    const parent = path.dirname(dir);
    if (parent === dir) {
      throw new Error(`Could not locate repository root from ${startUrl}`);
    }
    dir = parent;
  }
}

const PIPELINE_YAML_PATH = path.join(
  findRepoRoot(import.meta.url),
  "docs",
  "conventions",
  "pr-pipeline.yaml",
);

const REPO = "melodic-software/claude-code-plugins";
const SHA_A = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
const SHA_B = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";

function makeOpenPr(overrides: Partial<PullRequestQueueRecord>): PullRequestQueueRecord {
  return Object.freeze({
    id: "PR_x",
    number: 100,
    state: "OPEN",
    isDraft: false,
    isCrossRepository: false,
    isInMergeQueue: false,
    headRefName: "feat/sample",
    headRefOid: SHA_A,
    baseRefName: "main",
    baseRefOid: SHA_B,
    headRepositoryFullName: REPO,
    baseRepositoryFullName: REPO,
    mergeable: "MERGEABLE",
    mergeStateStatus: "CLEAN",
    createdAt: "2026-12-17T00:00:00Z",
    updatedAt: "2026-12-17T01:00:00Z",
    author: Object.freeze({ databaseId: 153232337, login: "kyle-sexton", type: "User" }),
    labels: Object.freeze([]),
    labelsTruncated: false,
    files: Object.freeze([]),
    filesTruncated: false,
    removalEvents: Object.freeze([]),
    addedEvents: Object.freeze([]),
    ...overrides,
  });
}

function makeReader(openPrs: readonly PullRequestQueueRecord[]): MergeQueueSnapshotReader {
  return Object.freeze({
    async readPullRequestQueueState() {
      return null;
    },
    async readWorkflowRunJobs() {
      return Object.freeze({ totalCount: 0, jobs: [], failedJobs: [], truncated: false });
    },
    async readCommitCheckRuns() {
      return Object.freeze([]);
    },
    async listOpenPullRequestsWithQueueState() {
      return openPrs;
    },
  });
}

test("findOldestActionableFragment ignores bump:none fragments and returns oldest major/minor/patch fragment", () => {
  const dir = mkdtempSync(path.join(tmpdir(), "watch-mq-frags-"));
  try {
    mkdirSync(path.join(dir, ".changes", "alpha"), { recursive: true });
    mkdirSync(path.join(dir, ".changes", "beta"), { recursive: true });
    writeFileSync(
      path.join(dir, ".changes", "alpha", "old-none.md"),
      "---\nbump: none\n---\n\nInternal doc tweak.\n",
    );
    writeFileSync(
      path.join(dir, ".changes", "alpha", "newer-patch.md"),
      "---\nbump: patch\n---\n\n### Fixed\n\n- Newer fix.\n",
    );
    writeFileSync(
      path.join(dir, ".changes", "beta", "older-minor.md"),
      "---\nbump: minor\n---\n\n### Added\n\n- Older feature.\n",
    );
    const timestamps: Record<string, string> = {
      ".changes/alpha/old-none.md": "2026-12-10T00:00:00Z",
      ".changes/alpha/newer-patch.md": "2026-12-16T10:00:00Z",
      ".changes/beta/older-minor.md": "2026-12-15T10:00:00Z",
    };
    const oldest = findOldestActionableFragment(dir, (_root, rel) => timestamps[rel] ?? null);
    assert.deepEqual(oldest, {
      path: ".changes/beta/older-minor.md",
      createdAt: "2026-12-15T10:00:00Z",
    });
    assert.equal(isActionableFragmentContent("---\nbump: none\n---\n"), false);
    assert.equal(isActionableFragmentContent("---\nbump: patch\n---\n"), true);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("buildWatchdogHealthInput flags foreign pull requests and picks the latest removal for the current head", () => {
  const removal = (reason: string, beforeCommitOid: string | null, createdAt: string) =>
    Object.freeze({ reason, beforeCommitOid, createdAt });
  const removalEvents = [
    removal("failed_checks", SHA_A, "2026-12-17T02:00:00Z"),
    removal("merge_conflict", null, "2026-12-17T02:00:00Z"),
    removal("manual", SHA_B, "2026-12-17T03:00:00Z"),
    removal("manual", SHA_A, "not-a-date"),
  ];
  const health = buildWatchdogHealthInput(
    [
      makeOpenPr({ number: 1, removalEvents }),
      makeOpenPr({ number: 2, removalEvents, isCrossRepository: true }),
      makeOpenPr({ number: 3, removalEvents, headRepositoryFullName: "someone/fork" }),
      makeOpenPr({ number: 4, removalEvents, baseRepositoryFullName: null }),
      makeOpenPr({ number: 5, headRefName: "release/plugins", isCrossRepository: true }),
      makeOpenPr({ number: 6, headRefName: "release/plugins", removalEvents }),
    ],
    new Set([153232337]),
    DEFAULT_MERGE_QUEUE_POLICY,
    { repository: REPO, releaseBranch: "release/plugins", oldestUnconsumedFragment: null },
  );
  assert.deepEqual(
    health.ejectedRegularPrs.map((pr) => [pr.number, pr.isCrossRepository, pr.lastRemovalReason]),
    [
      [1, false, "merge_conflict"],
      [2, true, "merge_conflict"],
      [3, true, "merge_conflict"],
      [4, true, "merge_conflict"],
    ],
  );
  assert.equal(health.openReleasePr?.number, 6);
  assert.equal(health.openReleasePr?.ejectionCountOnHead, 2);
  assert.equal(health.openReleasePr?.lastRemovalReason, "merge_conflict");
});

test("dry-run evaluates stale release PR, stale fragment, and stranded regular PR without writing", async () => {
  let wrote = false;
  const blockerPublisher: BlockerIssuePort = {
    async publishBlocker() {
      wrote = true;
      throw new Error("dry-run must not publish");
    },
    async closeResolvedBlocker() {
      wrote = true;
      throw new Error("dry-run must not close");
    },
  };
  const escalationPublisher: PrEscalationPort = {
    async escalatePr() {
      wrote = true;
      throw new Error("dry-run must not escalate");
    },
  };

  const now = new Date("2026-12-17T12:00:00Z");
  const openPrs = [
    makeOpenPr({
      number: 22430,
      headRefName: "release/plugins",
      createdAt: "2026-12-16T18:00:00Z",
      author: Object.freeze({ databaseId: 337859524, login: "melodic-release[bot]", type: "Bot" }),
      removalEvents: Object.freeze([
        Object.freeze({ reason: "failed_checks", beforeCommitOid: SHA_A, createdAt: "2026-12-17T03:00:00Z" }),
        Object.freeze({ reason: "failed_checks", beforeCommitOid: SHA_A, createdAt: "2026-12-17T04:00:00Z" }),
      ]),
    }),
    makeOpenPr({
      number: 22455,
      headRefName: "feat/conflict",
      removalEvents: Object.freeze([
        Object.freeze({ reason: "merge_conflict", beforeCommitOid: SHA_A, createdAt: "2026-12-17T10:30:00Z" }),
      ]),
    }),
  ];

  const report = await runWatchMergeQueueCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
      DRY_RUN: "true",
    },
    {
      reader: makeReader(openPrs),
      blockerPublisher,
      escalationPublisher,
      now: () => now,
      oldestFragment: { path: ".changes/review/item.md", createdAt: "2026-12-16T06:00:00Z" },
      writeStdout: () => {},
    },
  );

  assert.equal(wrote, false);
  assert.equal(report.dryRun, true);
  assert.equal(report.evaluation.intents.length, 3);
  assert.equal(report.publishedBlockers.length, 0);
  assert.equal(report.escalatedPrs.length, 0);
});

test("live mode publishes blockers, escalates stranded PRs, and auto-closes fragment blocker when .changes clears", async () => {
  const published: PublishBlockerRequest[] = [];
  const closed: CloseBlockerRequest[] = [];
  const escalated: EscalatePrRequest[] = [];

  const blockerPublisher: BlockerIssuePort = {
    async publishBlocker(request) {
      published.push(request);
      return Object.freeze({
        action: "created",
        issueNumber: 900,
        locked: true,
        triageDispatched: true,
        warnings: Object.freeze([]),
      });
    },
    async closeResolvedBlocker(request) {
      closed.push(request);
      return Object.freeze({
        action: "closed",
        closedIssues: Object.freeze([899]),
        warnings: Object.freeze([]),
      });
    },
  };
  const escalationPublisher: PrEscalationPort = {
    async escalatePr(request) {
      escalated.push(request);
      return Object.freeze({
        prNumber: request.prNumber,
        commentAction: "created",
        commentId: 77,
        label: request.label ?? "needs-session",
        labelAdded: true,
      });
    },
  };

  const now = new Date("2026-12-17T12:00:00Z");
  const openPrs = [
    makeOpenPr({
      number: 22430,
      headRefName: "release/plugins",
      createdAt: "2026-12-16T18:00:00Z",
      author: Object.freeze({ databaseId: 337859524, login: "melodic-release[bot]", type: "Bot" }),
    }),
    makeOpenPr({
      number: 22455,
      headRefName: "feat/conflict",
      removalEvents: Object.freeze([
        Object.freeze({ reason: "merge_conflict", beforeCommitOid: SHA_A, createdAt: "2026-12-17T10:30:00Z" }),
      ]),
    }),
  ];

  const report = await runWatchMergeQueueCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
      DRY_RUN: "false",
      WORKFLOW_RUN_URL: "https://github.com/melodic-software/claude-code-plugins/actions/runs/42",
    },
    {
      reader: makeReader(openPrs),
      blockerPublisher,
      escalationPublisher,
      now: () => now,
      oldestFragment: null,
      writeStdout: () => {},
    },
  );

  assert.equal(report.dryRun, false);
  assert.equal(published.length, 1);
  assert.equal(published[0]?.dedupeKey, "stale-release-pr:release/plugins");
  assert.equal(escalated.length, 1);
  assert.equal(escalated[0]?.prNumber, 22455);
  assert.equal(escalated[0]?.dedupeKey, "merge-queue-stranded-pr");
  assert.equal(escalated[0]?.label, "needs-session");
  assert.equal(closed.length, 1);
  assert.equal(closed[0]?.dedupeKey, "stale-unconsumed-fragment");
});

test("skips all GitHub reads and writes when watchdog.enabled is false", async () => {
  let readerCalled = false;
  const report = await runWatchMergeQueueCli(
    { GITHUB_REPOSITORY: REPO },
    {
      config: Object.freeze({
        policy: Object.freeze({
          ...DEFAULT_MERGE_QUEUE_POLICY,
          watchdog: Object.freeze({ ...DEFAULT_MERGE_QUEUE_POLICY.watchdog, enabled: false }),
        }),
        issueFieldIds: Object.freeze({}),
        selfMergingAppIds: Object.freeze([]),
      }),
      reader: {
        async readPullRequestQueueState() {
          readerCalled = true;
          return null;
        },
        async readWorkflowRunJobs() {
          readerCalled = true;
          return { totalCount: 0, jobs: [], failedJobs: [], truncated: false };
        },
        async readCommitCheckRuns() {
          readerCalled = true;
          return [];
        },
        async listOpenPullRequestsWithQueueState() {
          readerCalled = true;
          return [];
        },
      },
      writeStdout: () => {},
    },
  );
  assert.equal(readerCalled, false);
  assert.equal(report.enabled, false);
  assert.equal(report.evaluation.intents.length, 0);
});

test("auto-closes stale-unconsumed-fragment when only fresh fragments remain and queries release branch when open PR page is full", async () => {
  const closed: CloseBlockerRequest[] = [];
  const published: PublishBlockerRequest[] = [];
  const readerFilters: { headBranch: string | undefined; limit: number | undefined }[] = [];

  const fillerPrs = Array.from({ length: 100 }, (_, index) =>
    makeOpenPr({ number: 1000 + index, headRefName: `feat/pr-${index}` }),
  );
  const staleReleasePr = makeOpenPr({
    number: 22430,
    headRefName: "release/plugins",
    createdAt: "2026-12-16T18:00:00Z",
    author: Object.freeze({ databaseId: 337859524, login: "melodic-release[bot]", type: "Bot" }),
  });

  const reader: MergeQueueSnapshotReader = {
    async readPullRequestQueueState() {
      return null;
    },
    async readWorkflowRunJobs() {
      return Object.freeze({ totalCount: 0, jobs: [], failedJobs: [], truncated: false });
    },
    async readCommitCheckRuns() {
      return Object.freeze([]);
    },
    async listOpenPullRequestsWithQueueState(filter) {
      readerFilters.push({ headBranch: filter?.headBranch, limit: filter?.limit });
      if (filter?.headBranch === "release/plugins") {
        return [staleReleasePr];
      }
      return fillerPrs;
    },
  };

  const blockerPublisher: BlockerIssuePort = {
    async publishBlocker(request) {
      published.push(request);
      return Object.freeze({
        action: "created",
        issueNumber: 901,
        locked: true,
        triageDispatched: true,
        warnings: Object.freeze([]),
      });
    },
    async closeResolvedBlocker(request) {
      closed.push(request);
      return Object.freeze({
        action: "closed",
        closedIssues: Object.freeze([899]),
        warnings: Object.freeze([]),
      });
    },
  };
  const escalationPublisher: PrEscalationPort = {
    async escalatePr() {
      throw new Error("no regular PR should escalate");
    },
  };

  const now = new Date("2026-12-17T12:00:00Z");
  const report = await runWatchMergeQueueCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
      DRY_RUN: "false",
    },
    {
      reader,
      blockerPublisher,
      escalationPublisher,
      now: () => now,
      oldestFragment: { path: ".changes/review/fresh.md", createdAt: "2026-12-17T11:30:00Z" },
      writeStdout: () => {},
    },
  );

  assert.equal(readerFilters.length, 2);
  assert.equal(readerFilters[1]?.headBranch, "release/plugins");
  assert.equal(published.length, 1);
  assert.equal(published[0]?.dedupeKey, "stale-release-pr:release/plugins");
  assert.equal(closed.length, 1);
  assert.equal(closed[0]?.dedupeKey, "stale-unconsumed-fragment");
  assert.equal(report.closedFragmentBlocker?.action, "closed");
});

test("watchdog evaluates stale release PR and stranded regular PR across paginated GraphQL responses without files or per-PR hydration", async () => {
  const capturedPage = JSON.parse(
    readFileSync(new URL("./fixtures/open-prs-queue-state-page.json", import.meta.url), "utf8"),
  ) as {
    data: {
      repository: {
        pullRequests: {
          pageInfo: { hasNextPage: boolean; endCursor: string | null };
          nodes: Record<string, unknown>[];
        };
      };
    };
  };
  const capturedCursor = capturedPage.data.repository.pullRequests.pageInfo.endCursor;
  const capturedReleaseNode = capturedPage.data.repository.pullRequests.nodes.find(
    (node) => node.headRefName === "release/plugins",
  );
  const capturedRegularNode = capturedPage.data.repository.pullRequests.nodes.find(
    (node) => node.headRefName !== "release/plugins",
  );
  assert.ok(capturedReleaseNode && capturedRegularNode);

  const page1Response = structuredClone(capturedPage);
  page1Response.data.repository.pullRequests.nodes = [
    {
      ...structuredClone(capturedReleaseNode),
      createdAt: "2026-12-16T18:00:00Z",
      updatedAt: "2026-12-17T04:00:00Z",
      timelineItems: {
        nodes: [
          {
            __typename: "RemovedFromMergeQueueEvent",
            reason: "failed_checks",
            createdAt: "2026-12-17T04:00:00Z",
            beforeCommit: { oid: String(capturedReleaseNode.headRefOid) },
          },
        ],
      },
    },
  ];

  const page2Response = structuredClone(capturedPage);
  page2Response.data.repository.pullRequests.pageInfo = {
    hasNextPage: false,
    endCursor: null,
  };
  page2Response.data.repository.pullRequests.nodes = [
    {
      ...structuredClone(capturedRegularNode),
      mergeable: "CONFLICTING",
      mergeStateStatus: "DIRTY",
      createdAt: "2026-12-17T09:00:00Z",
      updatedAt: "2026-12-17T10:30:00Z",
      timelineItems: {
        nodes: [
          {
            __typename: "RemovedFromMergeQueueEvent",
            reason: "merge_conflict",
            createdAt: "2026-12-17T10:30:00Z",
            beforeCommit: { oid: String(capturedRegularNode.headRefOid) },
          },
        ],
      },
    },
  ];

  const graphqlCalls: { query: string; first: number | undefined; after: string | null }[] = [];
  const reader = createGitHubQueueReader({
    repository: REPO,
    github: async (_method, _path, body) => {
      const payload = body as {
        query?: string;
        variables?: { first?: number; after?: string | null };
      };
      const after = payload.variables?.after ?? null;
      graphqlCalls.push({
        query: payload.query ?? "",
        first: payload.variables?.first,
        after,
      });
      return after === null ? page1Response : page2Response;
    },
  });

  const report = await runWatchMergeQueueCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRUSTED_ACTOR_IDS_JSON: "[153232337]",
      DRY_RUN: "true",
    },
    {
      reader,
      now: () => new Date("2026-12-17T12:00:00Z"),
      oldestFragment: null,
      writeStdout: () => {},
    },
  );

  assert.equal(graphqlCalls.length, 2);
  assert.deepEqual(
    graphqlCalls.map((call) => ({ first: call.first, after: call.after })),
    [
      { first: 20, after: null },
      { first: 20, after: capturedCursor },
    ],
  );
  for (const call of graphqlCalls) {
    assert.equal(call.query.includes("files("), false);
    assert.equal(call.query.includes("pullRequest(number:"), false);
  }
  assert.equal(report.evaluation.intents.length, 2);
  assert.equal(report.evaluation.intents[0]?.kind, "FileBlockerIssue");
  assert.equal(report.evaluation.intents[1]?.kind, "EscalateStrandedPr");
});

test("writes human-readable domain summary to GITHUB_STEP_SUMMARY for healthy, alerted, and disabled runs", async () => {
  const dir = mkdtempSync(path.join(tmpdir(), "watch-mq-summary-"));
  try {
    const healthyPath = path.join(dir, "healthy.md");
    await runWatchMergeQueueCli(
      {
        GITHUB_REPOSITORY: REPO,
        PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
        DRY_RUN: "false",
        GITHUB_STEP_SUMMARY: healthyPath,
      },
      {
        reader: makeReader([makeOpenPr({ number: 120 })]),
        blockerPublisher: {
          async publishBlocker() {
            throw new Error("no alerts expected");
          },
          async closeResolvedBlocker() {
            return Object.freeze({
              action: "none-open",
              closedIssues: Object.freeze([]),
              warnings: Object.freeze([]),
            });
          },
        },
        escalationPublisher: {
          async escalatePr() {
            throw new Error("no escalation expected");
          },
        },
        now: () => new Date("2026-12-17T12:00:00Z"),
        oldestFragment: null,
        writeStdout: () => {},
      },
    );
    const healthySummary = readFileSync(healthyPath, "utf8");
    assert.match(healthySummary, /Maintenance Monitor Signals: Merge Queue Watchdog/);
    assert.match(healthySummary, /Healthy \(0 alerts\)/);
    assert.match(healthySummary, /Open PRs evaluated:\*\* 1/);
    assert.match(healthySummary, /Release PR:\*\* None open/);

    const alertedPath = path.join(dir, "alerted.md");
    await runWatchMergeQueueCli(
      {
        GITHUB_REPOSITORY: REPO,
        PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
        TRUSTED_ACTOR_IDS_JSON: "[153232337]",
        DRY_RUN: "false",
        GITHUB_STEP_SUMMARY: alertedPath,
      },
      {
        reader: makeReader([
          makeOpenPr({
            number: 22430,
            headRefName: "release/plugins",
            createdAt: "2026-12-16T18:00:00Z",
          }),
        ]),
        blockerPublisher: {
          async publishBlocker() {
            return Object.freeze({
              action: "created",
              issueNumber: 902,
              locked: true,
              triageDispatched: true,
              warnings: Object.freeze([]),
            });
          },
          async closeResolvedBlocker() {
            return Object.freeze({
              action: "closed",
              closedIssues: Object.freeze([899]),
              warnings: Object.freeze([]),
            });
          },
        },
        escalationPublisher: {
          async escalatePr() {
            throw new Error("no regular PR");
          },
        },
        now: () => new Date("2026-12-17T12:00:00Z"),
        oldestFragment: null,
        writeStdout: () => {},
      },
    );
    const alertedSummary = readFileSync(alertedPath, "utf8");
    assert.match(alertedSummary, /1 alert\(s\) raised/);
    assert.match(alertedSummary, /Release PR:\*\* #22430/);
    assert.match(alertedSummary, /Blocker `stale-release-pr:release\/plugins`: created \(#902\)/);
    assert.match(alertedSummary, /Closed resolved fragment blocker\(s\): #899/);

    const disabledPath = path.join(dir, "disabled.md");
    await runWatchMergeQueueCli(
      { GITHUB_REPOSITORY: REPO, GITHUB_STEP_SUMMARY: disabledPath },
      {
        config: Object.freeze({
          policy: Object.freeze({
            ...DEFAULT_MERGE_QUEUE_POLICY,
            watchdog: Object.freeze({ ...DEFAULT_MERGE_QUEUE_POLICY.watchdog, enabled: false }),
          }),
          issueFieldIds: Object.freeze({}),
          selfMergingAppIds: Object.freeze([]),
        }),
        writeStdout: () => {},
      },
    );
    const disabledSummary = readFileSync(disabledPath, "utf8");
    assert.match(disabledSummary, /Disabled \(`watchdog\.enabled = false`\)/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("keeps the fragment blocker open when git cannot date an actionable fragment", async (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "watch-mq-undated-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  mkdirSync(path.join(dir, ".changes", "alpha"), { recursive: true });
  writeFileSync(path.join(dir, ".changes", "alpha", "fix.md"), "---\nbump: patch\n---\n");
  const refuse = async () => assert.fail("no blocker or escalation write is expected");

  const report = await runWatchMergeQueueCli(
    { GITHUB_REPOSITORY: REPO, REPO_ROOT: dir, TRUSTED_ACTOR_IDS_JSON: "[]" },
    {
      reader: makeReader([]),
      blockerPublisher: { publishBlocker: refuse, closeResolvedBlocker: refuse },
      escalationPublisher: { escalatePr: refuse },
      readFileCommitTimestamp: () => null,
      writeStdout: () => {},
    },
  );

  assert.equal(report.closedFragmentBlocker, null);
  assert.deepEqual(report.evaluation.skipped, [
    { subject: "fragment:.changes/alpha/fix.md", reason: "invalid-timestamp" },
  ]);
});
