// test-scope: .github/capabilities/merge-queue/run-classify-ejection.ts .github/capabilities/merge-queue/classify-ejection.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/queue-ref.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/pr-pipeline/dependabot-policy.mjs .github/scripts/lib/github-client.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/actions/log-api-budget/rate-guard.mjs .github/actions/log-api-budget/rate-limits.json lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml .github/scripts/lib/fixtures/trusted-actors.json .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { loadTrustedActorIdSet } from "./run-classify-ejection.ts";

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
const TRUSTED_ACTORS_PATH = join(
  REPO_ROOT,
  ".github",
  "scripts",
  "lib",
  "fixtures",
  "trusted-actors.json",
);
const CLI_PATH = fileURLToPath(new URL("./run-classify-ejection.ts", import.meta.url));

const BASE_SHA = "1111111111111111111111111111111111111111";
const HEAD_SHA = "2222222222222222222222222222222222222222";
const MERGE_GROUP_SHA = "3333333333333333333333333333333333333333";
const REPO = "melodic-software/claude-code-plugins";

interface CliRunResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
  readonly calls: readonly string[];
}

function makeRawPr(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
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
    headRepository: { nameWithOwner: REPO },
    baseRepository: { nameWithOwner: REPO },
    mergeable: "MERGEABLE",
    mergeStateStatus: "CLEAN",
    createdAt: "2026-12-17T00:00:00Z",
    updatedAt: "2026-12-17T01:00:00Z",
    author: { __typename: "User", databaseId: 153232337, login: "kyle-sexton" },
    labels: { pageInfo: { hasNextPage: false }, nodes: [] },
    files: { pageInfo: { hasNextPage: false }, nodes: [{ path: "plugins/example/README.md" }] },
    timelineItems: {
      nodes: [
        {
          __typename: "RemovedFromMergeQueueEvent",
          reason: "failed_checks",
          createdAt: "2026-12-17T01:05:00Z",
          beforeCommit: { oid: HEAD_SHA },
        },
      ],
    },
    ...overrides,
  };
}

function runCliWithMockFetch(
  env: Record<string, string>,
  mockResponses: {
    readonly pr?: Record<string, unknown> | null;
    readonly jobs?: readonly { readonly name: string; readonly conclusion: string }[];
  } = {},
): CliRunResult {
  const dir = mkdtempSync(join(tmpdir(), "classify-ejection-cli-"));
  try {
    const logPath = join(dir, "calls.log");
    const mockPath = join(dir, "mock.json");
    const preloadPath = join(dir, "preload.mjs");
    writeFileSync(
      mockPath,
      JSON.stringify({
        pr: mockResponses.pr ?? null,
        jobs: mockResponses.jobs ?? [{ name: "Test Node", conclusion: "failure" }],
      }),
      "utf8",
    );
    writeFileSync(
      preloadPath,
      `
import { appendFileSync, readFileSync } from "node:fs";
const mock = JSON.parse(readFileSync(${JSON.stringify(mockPath)}, "utf8"));
const logPath = ${JSON.stringify(logPath)};
globalThis.fetch = async (input) => {
  const url = typeof input === "string" ? input : input.url;
  appendFileSync(logPath, url + "\\n", "utf8");
  const headers = { "content-type": "application/json" };
  if (url.includes("/graphql")) {
    return new Response(
      JSON.stringify({ data: { repository: { pullRequest: mock.pr } } }),
      { status: 200, headers },
    );
  }
  if (url.includes("/actions/runs/") && url.includes("/jobs")) {
    return new Response(
      JSON.stringify({ total_count: mock.jobs.length, jobs: mock.jobs }),
      { status: 200, headers },
    );
  }
  return new Response(JSON.stringify({ message: "not found" }), { status: 404, headers });
};
`,
      "utf8",
    );
    const res = spawnSync(
      process.execPath,
      ["--import", pathToFileURL(preloadPath).href, CLI_PATH],
      {
        encoding: "utf8",
        env: {
          PATH: process.env.PATH ?? "",
          GH_TOKEN: "test-token",
          ...env,
        },
      },
    );
    const calls = existsSync(logPath)
      ? readFileSync(logPath, "utf8").split(/\r?\n/u).filter(Boolean)
      : [];
    return {
      status: res.status ?? 1,
      stdout: res.stdout ?? "",
      stderr: res.stderr ?? "",
      calls,
    };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("classifies actionable regular-PR merge_group failure as unblock with complete optionsJson", () => {
  const res = runCliWithMockFetch(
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
    { pr: makeRawPr() },
  );
  assert.equal(res.status, 0, res.stderr);
  const parsed = JSON.parse(res.stdout) as {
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

test("routes incident #22430 release/plugins ejection to route-release-blocker with empty optionsJson", () => {
  const res = runCliWithMockFetch(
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
      pr: makeRawPr({
        headRefName: "release/plugins",
        author: { __typename: "Bot", databaseId: 337859524, login: "melodic-release" },
      }),
    },
  );
  assert.equal(res.status, 0, res.stderr);
  const parsed = JSON.parse(res.stdout) as {
    decision: { kind: string };
    optionsJson: string;
  };
  assert.equal(parsed.decision.kind, "route-release-blocker");
  assert.equal(parsed.optionsJson, "");
});

test("escalates regular PR touching protected workflow files and rejects fork repository mismatch", () => {
  const escalatedRes = runCliWithMockFetch(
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
      pr: makeRawPr({
        files: { pageInfo: { hasNextPage: false }, nodes: [{ path: ".github/workflows/ci.yml" }] },
      }),
    },
  );
  assert.equal(escalatedRes.status, 0, escalatedRes.stderr);
  const escalated = JSON.parse(escalatedRes.stdout) as {
    decision: { kind: string; reason: string };
  };
  assert.equal(escalated.decision.kind, "escalate");
  assert.equal(escalated.decision.reason, "protected-files");

  const forkRes = runCliWithMockFetch(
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
      pr: makeRawPr({
        headRepository: { nameWithOwner: "outsider/claude-code-plugins" },
      }),
    },
  );
  assert.equal(forkRes.status, 0, forkRes.stderr);
  const forkIgnored = JSON.parse(forkRes.stdout) as {
    decision: { kind: string; reason: string };
  };
  assert.equal(forkIgnored.decision.kind, "ignore");
  assert.equal(forkIgnored.decision.reason, "pr-is-fork");
});

test("fast-paths invalid queue refs, non-failure conclusions, and non-merge-group events without API calls", () => {
  const cases = [
    { WR_EVENT: "pull_request", WR_CONCLUSION: "failure", WR_HEAD_BRANCH: "feat/x" },
    {
      WR_EVENT: "merge_group",
      WR_CONCLUSION: "success",
      WR_HEAD_BRANCH: `gh-readonly-queue/main/pr-1-${BASE_SHA}`,
    },
    { WR_EVENT: "merge_group", WR_CONCLUSION: "failure", WR_HEAD_BRANCH: "main" },
  ];
  for (const env of cases) {
    const res = runCliWithMockFetch(env);
    assert.equal(res.status, 0, res.stderr);
    assert.equal(res.calls.length, 0);
    const parsed = JSON.parse(res.stdout) as { decision: { kind: string } };
    assert.equal(parsed.decision.kind, "ignore");
  }

  const ids = loadTrustedActorIdSet({ TRUSTED_ACTORS_FILE: TRUSTED_ACTORS_PATH });
  assert.ok(ids.size > 0);
});
