// test-scope: .github/capabilities/plugin-release/run-circuit-breaker.ts .github/capabilities/plugin-release/circuit-breaker.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/capabilities/merge-queue/fixtures/commit-4c46c12-check-runs.json .github/scripts/lib/github-client.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml .github/actions/log-api-budget/rate-limits.json .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { blockerDedupeMarker } from "../merge-queue/blocker-issue-publisher.ts";
import {
  RELEASE_BLOCKER_DEDUPE_KEY,
  renderCircuitBreakerStateMarker,
} from "./run-circuit-breaker.ts";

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
const CHECK_RUNS_FIXTURE = JSON.parse(
  readFileSync(
    join(REPO_ROOT, ".github", "capabilities", "merge-queue", "fixtures", "commit-4c46c12-check-runs.json"),
    "utf8",
  ),
) as Record<string, unknown>;
const CLI_PATH = fileURLToPath(new URL("./run-circuit-breaker.ts", import.meta.url));

const BASE_SHA = "1111111111111111111111111111111111111111";
const NEW_MAIN_SHA = "2222222222222222222222222222222222222222";
const HEAD_SHA = "eb52bc925b34b00091844425df679f771586f097";
const MERGE_GROUP_OID_1 = "392afb0b5572a99f08994676857b7c978dc0cc30";
const MERGE_GROUP_OID_2 = "4c46c12fcc0afde795976b7305b1f520a7ae2d23";
const REPO = "melodic-software/claude-code-plugins";

interface MockSpec {
  readonly issues?: readonly Record<string, unknown>[];
  readonly checkRunsByOid?: Record<string, { readonly status?: number; readonly body: unknown }>;
}

interface CliResult {
  readonly status: number;
  readonly stdout: string;
  readonly stderr: string;
  readonly calls: readonly string[];
}

function runCircuitBreakerCli(
  mode: string,
  payload: unknown,
  env: Record<string, string> = {},
  mock: MockSpec = {},
): CliResult {
  const dir = mkdtempSync(join(tmpdir(), "cb-cli-test-"));
  try {
    const logPath = join(dir, "calls.log");
    const mockPath = join(dir, "mock.json");
    const preloadPath = join(dir, "preload.mjs");
    writeFileSync(
      mockPath,
      JSON.stringify({
        issues: mock.issues ?? [],
        checkRunsByOid: mock.checkRunsByOid ?? {},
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
  if (url.includes("/issues?")) {
    return new Response(JSON.stringify(mock.issues), { status: 200, headers });
  }
  const match = /\\/commits\\/([^/?]+)\\/check-runs/u.exec(url);
  if (match && match[1]) {
    const entry = mock.checkRunsByOid[match[1].toLowerCase()];
    if (entry) {
      return new Response(JSON.stringify(entry.body), { status: entry.status ?? 200, headers });
    }
    return new Response(JSON.stringify({ total_count: 0, check_runs: [] }), { status: 200, headers });
  }
  return new Response(JSON.stringify({ message: "unexpected route" }), { status: 404, headers });
};
`,
      "utf8",
    );
    const res = spawnSync(
      process.execPath,
      ["--import", pathToFileURL(preloadPath).href, CLI_PATH, mode],
      {
        encoding: "utf8",
        input: JSON.stringify(payload),
        env: {
          PATH: process.env.PATH ?? "",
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

function withCustomPipelineYaml<T>(yamlText: string, fn: (configPath: string) => T): T {
  const dir = mkdtempSync(join(tmpdir(), "cb-yaml-"));
  try {
    const configPath = join(dir, "pr-pipeline.yaml");
    writeFileSync(configPath, yamlText, "utf8");
    return fn(configPath);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("evaluate trips on 2 ejections, locates open bot blocker via state marker, and resumes on main advance", () => {
  const trippedRes = runCircuitBreakerCli(
    "evaluate",
    {
      prNumber: 22430,
      headSha: HEAD_SHA,
      baseSha: BASE_SHA,
      currentMainSha: BASE_SHA,
      isInMergeQueue: false,
      hasHoldLabel: false,
      mergeable: "MERGEABLE",
      prCiState: "success",
      mainTouchedReleaseFiles: false,
      rebuildsOnCurrentBase: 0,
      ejectionsOnHead: [
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T01:00:00Z" },
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T02:00:00Z" },
      ],
    },
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
  );
  assert.equal(trippedRes.status, 0, trippedRes.stderr);
  const tripped = JSON.parse(trippedRes.stdout) as { action: string; reason: string };
  assert.equal(tripped.action, "trip-blocker");
  assert.equal(tripped.reason, "ejection-threshold-reached");

  const marker = renderCircuitBreakerStateMarker(BASE_SHA, HEAD_SHA);
  const dedupe = blockerDedupeMarker(RELEASE_BLOCKER_DEDUPE_KEY);
  const heldRes = runCircuitBreakerCli(
    "evaluate",
    {
      prNumber: 22430,
      headSha: HEAD_SHA,
      baseSha: BASE_SHA,
      currentMainSha: BASE_SHA,
      isInMergeQueue: false,
      hasHoldLabel: false,
      mergeable: "MERGEABLE",
      prCiState: "success",
      mainTouchedReleaseFiles: false,
      rebuildsOnCurrentBase: 0,
      ejectionsOnHead: [],
    },
    {
      GITHUB_REPOSITORY: REPO,
      BLOCKER_READ_TOKEN: "test-token",
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
    },
    {
      issues: [
        { number: 10, user: { login: "someone-else" }, body: `${dedupe}\n${marker}` },
        { number: 777, user: { login: "github-actions[bot]" }, body: `${dedupe}\n\n${marker}` },
      ],
    },
  );
  assert.equal(heldRes.status, 0, heldRes.stderr);
  const held = JSON.parse(heldRes.stdout) as {
    action: string;
    reason: string;
    blockerIssueNumber: number;
  };
  assert.equal(held.action, "hold-waiting-for-main");
  assert.equal(held.reason, "blocker-active-for-base");
  assert.equal(held.blockerIssueNumber, 777);

  const resumedRes = runCircuitBreakerCli(
    "evaluate",
    {
      prNumber: 22430,
      headSha: HEAD_SHA,
      baseSha: BASE_SHA,
      currentMainSha: NEW_MAIN_SHA,
      isInMergeQueue: false,
      hasHoldLabel: false,
      mergeable: "MERGEABLE",
      prCiState: "success",
      mainTouchedReleaseFiles: false,
      rebuildsOnCurrentBase: 0,
      ejectionsOnHead: [],
    },
    {
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      ACTIVE_BLOCKER_JSON: JSON.stringify({
        issueNumber: 777,
        trippedBaseSha: BASE_SHA,
        trippedHeadSha: HEAD_SHA,
      }),
    },
  );
  assert.equal(resumedRes.status, 0, resumedRes.stderr);
  const resumed = JSON.parse(resumedRes.stdout) as { action: string; reason: string };
  assert.equal(resumed.action, "resume");
  assert.equal(resumed.reason, "main-advanced");
});

test("enriches beforeCommitOid check runs and trips same-check-failure-threshold-reached when configured below trip-after-ejections", () => {
  const yaml = `
version: 2
merge-queue:
  release-circuit-breaker:
    trip-after-ejections: 5
    trip-after-same-check-failures: 2
`;
  withCustomPipelineYaml(yaml, (configPath) => {
    const res = runCircuitBreakerCli(
      "evaluate",
      {
        prNumber: 22430,
        headSha: HEAD_SHA,
        baseSha: BASE_SHA,
        currentMainSha: BASE_SHA,
        isInMergeQueue: false,
        hasHoldLabel: false,
        mergeable: "MERGEABLE",
        prCiState: "success",
        mainTouchedReleaseFiles: false,
        rebuildsOnCurrentBase: 0,
        ejectionsOnHead: [
          {
            reason: "failed_checks",
            beforeCommitOid: MERGE_GROUP_OID_1,
            createdAt: "2026-12-17T17:31:46Z",
            onCurrentHead: true,
          },
          {
            reason: "failed_checks",
            beforeCommitOid: MERGE_GROUP_OID_2,
            createdAt: "2026-12-17T18:35:17Z",
            onCurrentHead: true,
          },
        ],
      },
      {
        GITHUB_REPOSITORY: REPO,
        BLOCKER_READ_TOKEN: "test-token",
        PIPELINE_CONFIG_FILE: configPath,
      },
      {
        checkRunsByOid: {
          [MERGE_GROUP_OID_1]: { body: CHECK_RUNS_FIXTURE },
          [MERGE_GROUP_OID_2]: { body: CHECK_RUNS_FIXTURE },
        },
      },
    );
    assert.equal(res.status, 0, res.stderr);
    const decision = JSON.parse(res.stdout) as {
      action: string;
      reason: string;
      repeatedFailingChecks: string[];
    };
    assert.equal(decision.action, "trip-blocker");
    assert.equal(decision.reason, "same-check-failure-threshold-reached");
    assert.deepEqual(decision.repeatedFailingChecks, ["Verify Test Scope / Verify Test Scope (1)"]);
    const checkRunCalls = res.calls.filter((u) => u.includes("/check-runs"));
    assert.equal(checkRunCalls.length, 2);

    const dedupRes = runCircuitBreakerCli(
      "evaluate",
      {
        prNumber: 22430,
        headSha: HEAD_SHA,
        baseSha: BASE_SHA,
        currentMainSha: BASE_SHA,
        isInMergeQueue: false,
        hasHoldLabel: false,
        mergeable: "MERGEABLE",
        prCiState: "success",
        mainTouchedReleaseFiles: false,
        rebuildsOnCurrentBase: 0,
        ejectionsOnHead: [
          {
            reason: "failed_checks",
            beforeCommitOid: HEAD_SHA,
            createdAt: "2026-12-17T17:31:46Z",
          },
          {
            reason: "failed_checks",
            beforeCommitOid: HEAD_SHA,
            createdAt: "2026-12-17T18:35:17Z",
          },
        ],
      },
      {
        GITHUB_REPOSITORY: REPO,
        BLOCKER_READ_TOKEN: "test-token",
        PIPELINE_CONFIG_FILE: configPath,
      },
      {
        checkRunsByOid: {
          [HEAD_SHA]: { body: CHECK_RUNS_FIXTURE },
        },
      },
    );
    assert.equal(dedupRes.status, 0, dedupRes.stderr);
    const dedupDecision = JSON.parse(dedupRes.stdout) as {
      action: string;
      reason: string;
      repeatedFailingChecks: string[];
    };
    assert.equal(dedupDecision.action, "trip-blocker");
    assert.equal(dedupDecision.reason, "same-check-failure-threshold-reached");
    assert.deepEqual(dedupDecision.repeatedFailingChecks, [
      "Verify Test Scope / Verify Test Scope (1)",
    ]);
    assert.equal(
      dedupRes.calls.filter((u) => u.includes("/check-runs")).length,
      1,
      "duplicate beforeCommitOid must be fetched only once",
    );

    const rollupOnlyRes = runCircuitBreakerCli(
      "evaluate",
      {
        prNumber: 22430,
        headSha: HEAD_SHA,
        baseSha: BASE_SHA,
        currentMainSha: BASE_SHA,
        isInMergeQueue: false,
        hasHoldLabel: false,
        mergeable: "MERGEABLE",
        prCiState: "success",
        mainTouchedReleaseFiles: false,
        rebuildsOnCurrentBase: 0,
        ejectionsOnHead: [
          { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_1, createdAt: "2026-12-17T17:31:46Z", onCurrentHead: true },
          { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_2, createdAt: "2026-12-17T18:35:17Z", onCurrentHead: true },
        ],
      },
      {
        GITHUB_REPOSITORY: REPO,
        BLOCKER_READ_TOKEN: "test-token",
        PIPELINE_CONFIG_FILE: configPath,
      },
      {
        checkRunsByOid: {
          [MERGE_GROUP_OID_1]: {
            body: {
              total_count: 1,
              check_runs: [{ name: "CI Status", status: "completed", conclusion: "failure", details_url: null }],
            },
          },
          [MERGE_GROUP_OID_2]: {
            body: {
              total_count: 1,
              check_runs: [{ name: "CI Status", status: "completed", conclusion: "failure", details_url: null }],
            },
          },
        },
      },
    );
    assert.equal(rollupOnlyRes.status, 0, rollupOnlyRes.stderr);
    const rollupDecision = JSON.parse(rollupOnlyRes.stdout) as {
      action: string;
      reason: string;
      repeatedFailingChecks: string[];
    };
    assert.equal(rollupDecision.action, "trip-blocker");
    assert.equal(rollupDecision.reason, "same-check-failure-threshold-reached");
    assert.deepEqual(rollupDecision.repeatedFailingChecks, ["CI Status"]);

    const degradedRes = runCircuitBreakerCli(
      "evaluate",
      {
        prNumber: 22430,
        headSha: HEAD_SHA,
        baseSha: BASE_SHA,
        currentMainSha: BASE_SHA,
        isInMergeQueue: false,
        hasHoldLabel: false,
        mergeable: "MERGEABLE",
        prCiState: "success",
        mainTouchedReleaseFiles: false,
        rebuildsOnCurrentBase: 0,
        ejectionsOnHead: [
          { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_1, createdAt: "2026-12-17T17:31:46Z", onCurrentHead: true },
          { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_2, createdAt: "2026-12-17T18:35:17Z", onCurrentHead: true },
        ],
      },
      {
        GITHUB_REPOSITORY: REPO,
        BLOCKER_READ_TOKEN: "test-token",
        PIPELINE_CONFIG_FILE: configPath,
      },
      {
        checkRunsByOid: {
          [MERGE_GROUP_OID_1]: { status: 403, body: { message: "Resource not accessible by integration" } },
          [MERGE_GROUP_OID_2]: { status: 403, body: { message: "Resource not accessible by integration" } },
        },
      },
    );
    assert.equal(degradedRes.status, 0, degradedRes.stderr);
    const degraded = JSON.parse(degradedRes.stdout) as { action: string };
    assert.equal(degraded.action, "enqueue");
    assert.match(degradedRes.stderr, /check-run lookup failed/u);

    const activeBlockerHeldRes = runCircuitBreakerCli(
      "evaluate",
      {
        prNumber: 22430,
        headSha: HEAD_SHA,
        baseSha: BASE_SHA,
        currentMainSha: BASE_SHA,
        isInMergeQueue: false,
        hasHoldLabel: false,
        mergeable: "MERGEABLE",
        prCiState: "success",
        mainTouchedReleaseFiles: false,
        rebuildsOnCurrentBase: 0,
        ejectionsOnHead: [
          { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_1, createdAt: "2026-12-17T17:31:46Z", onCurrentHead: true },
          { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_2, createdAt: "2026-12-17T18:35:17Z", onCurrentHead: true },
        ],
      },
      {
        GITHUB_REPOSITORY: REPO,
        BLOCKER_READ_TOKEN: "test-token",
        PIPELINE_CONFIG_FILE: configPath,
        ACTIVE_BLOCKER_JSON: JSON.stringify({
          issueNumber: 777,
          trippedBaseSha: BASE_SHA,
          trippedHeadSha: HEAD_SHA,
        }),
      },
      {
        checkRunsByOid: {
          [MERGE_GROUP_OID_1]: { body: CHECK_RUNS_FIXTURE },
          [MERGE_GROUP_OID_2]: { body: CHECK_RUNS_FIXTURE },
        },
      },
    );
    assert.equal(activeBlockerHeldRes.status, 0, activeBlockerHeldRes.stderr);
    const activeBlockerHeld = JSON.parse(activeBlockerHeldRes.stdout) as {
      action: string;
      reason: string;
    };
    assert.equal(activeBlockerHeld.action, "hold-waiting-for-main");
    assert.equal(activeBlockerHeld.reason, "blocker-active-for-base");
    assert.equal(
      activeBlockerHeldRes.calls.filter((u) => u.includes("/check-runs")).length,
      0,
      "active blocker hold must skip check-run API lookups",
    );
  });

  const highThresholdYaml = `
version: 2
merge-queue:
  release-circuit-breaker:
    trip-after-ejections: 10
    trip-after-same-check-failures: 7
`;
  withCustomPipelineYaml(highThresholdYaml, (configPath) => {
    const oids = Array.from({ length: 7 }, (_, idx) => `${String(idx + 1).repeat(40)}`);
    const checkRunsByOid: Record<string, { readonly body: unknown }> = {};
    for (const oid of oids) {
      checkRunsByOid[oid] = { body: CHECK_RUNS_FIXTURE };
    }
    const highRes = runCircuitBreakerCli(
      "evaluate",
      {
        prNumber: 22430,
        headSha: HEAD_SHA,
        baseSha: BASE_SHA,
        currentMainSha: BASE_SHA,
        isInMergeQueue: false,
        hasHoldLabel: false,
        mergeable: "MERGEABLE",
        prCiState: "success",
        mainTouchedReleaseFiles: false,
        rebuildsOnCurrentBase: 0,
        ejectionsOnHead: oids.map((oid, idx) => ({
          reason: "failed_checks",
          beforeCommitOid: oid,
          createdAt: `2026-12-17T1${idx}:00:00Z`,
          onCurrentHead: true,
        })),
      },
      {
        GITHUB_REPOSITORY: REPO,
        BLOCKER_READ_TOKEN: "test-token",
        PIPELINE_CONFIG_FILE: configPath,
      },
      { checkRunsByOid },
    );
    assert.equal(highRes.status, 0, highRes.stderr);
    const highDecision = JSON.parse(highRes.stdout) as {
      action: string;
      reason: string;
      repeatedFailingChecks: string[];
    };
    assert.equal(highDecision.action, "trip-blocker");
    assert.equal(highDecision.reason, "same-check-failure-threshold-reached");
    assert.deepEqual(highDecision.repeatedFailingChecks, [
      "Verify Test Scope / Verify Test Scope (1)",
    ]);
    assert.equal(highRes.calls.filter((u) => u.includes("/check-runs")).length, 7);
  });
});

test("check-queue-head allows below threshold and blocks once ejection threshold is reached", () => {
  const allowedRes = runCircuitBreakerCli(
    "check-queue-head",
    {
      headSha: HEAD_SHA,
      ejectionsOnHead: [
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T01:00:00Z" },
      ],
    },
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
  );
  assert.equal(allowedRes.status, 0, allowedRes.stderr);
  const allowed = JSON.parse(allowedRes.stdout) as {
    allow: boolean;
    actionableEjectionCount: number;
  };
  assert.equal(allowed.allow, true);
  assert.equal(allowed.actionableEjectionCount, 1);

  const blockedRes = runCircuitBreakerCli(
    "check-queue-head",
    {
      headSha: HEAD_SHA,
      ejectionsOnHead: [
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T01:00:00Z" },
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T02:00:00Z" },
      ],
    },
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
  );
  assert.equal(blockedRes.status, 0, blockedRes.stderr);
  const blocked = JSON.parse(blockedRes.stdout) as { allow: boolean; reason: string };
  assert.equal(blocked.allow, false);
  assert.equal(blocked.reason, "ejection-threshold-reached");
});

test("check-queue-head counts only actionable ejections that belong to the current head", () => {
  const createdAt = "2026-12-17T01:00:00Z";
  const other = "f".repeat(40);
  const res = runCircuitBreakerCli(
    "check-queue-head",
    {
      headSha: HEAD_SHA,
      ejectionsOnHead: [
        { reason: " FAILED_CHECKS ", beforeCommitOid: null, createdAt },
        { reason: "failed_checks", beforeCommitOid: other, createdAt, onCurrentHead: true },
        { reason: "failed_checks", beforeCommitOid: other, createdAt },
        { reason: "manual", beforeCommitOid: HEAD_SHA, createdAt },
      ],
    },
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
  );
  assert.equal(res.status, 0, res.stderr);
  assert.equal(JSON.parse(res.stdout).actionableEjectionCount, 2);
});

test("evaluate decides queue, hold-label and resume cases without a check-run read", () => {
  const ejection = { reason: "failed_checks", beforeCommitOid: MERGE_GROUP_OID_1, onCurrentHead: true };
  const base = {
    prNumber: 22430,
    headSha: HEAD_SHA,
    baseSha: BASE_SHA,
    currentMainSha: BASE_SHA,
    mergeable: "MERGEABLE",
    prCiState: "success",
    rebuildsOnCurrentBase: 0,
    ejectionsOnHead: [{ ...ejection, createdAt: "2026-12-17T01:00:00Z" }],
  };
  const activeBlocker = { issueNumber: 777, trippedBaseSha: BASE_SHA, trippedHeadSha: HEAD_SHA };
  for (const [overrides, reason] of [
    [{ isInMergeQueue: true, activeBlocker: null }, "already-in-merge-queue"],
    [{ hasHoldLabel: true, activeBlocker: null }, "hold-label-present"],
    [{ currentMainSha: NEW_MAIN_SHA, activeBlocker }, "main-advanced"],
  ] as const) {
    const res = runCircuitBreakerCli(
      "evaluate",
      { ...base, ...overrides },
      { GITHUB_REPOSITORY: REPO, BLOCKER_READ_TOKEN: "test-token" },
    );
    assert.equal(res.status, 0, res.stderr);
    assert.equal(JSON.parse(res.stdout).reason, reason);
    assert.deepEqual(res.calls, []);
  }
});
