// test-scope: .github/capabilities/plugin-release/run-release-blocker.ts .github/capabilities/plugin-release/run-circuit-breaker.ts .github/capabilities/plugin-release/circuit-breaker.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/capabilities/merge-queue/config.ts .github/scripts/lib/github-client.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs .github/scripts/lib/step-runtime.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml
import assert from "node:assert/strict";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { blockerDedupeMarker } from "../merge-queue/blocker-issue-publisher.ts";
import {
  RELEASE_BLOCKER_DEDUPE_KEY,
  STALE_RELEASE_PR_DEDUPE_KEY,
  renderCircuitBreakerStateMarker,
} from "./run-circuit-breaker.ts";
import { renderReleaseBlockerBody, runReleaseBlockerCli } from "./run-release-blocker.ts";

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

const PIPELINE_YAML_PATH = join(
  findRepoRoot(import.meta.url),
  "docs",
  "conventions",
  "pr-pipeline.yaml",
);

const BASE_SHA = "1111111111111111111111111111111111111111";
const HEAD_SHA = "2222222222222222222222222222222222222222";
const REPO = "melodic-software/claude-code-plugins";

test("files locked Bug issue with models.issue-status.field-id from YAML when circuit breaker trips", async () => {
  const calls: { method: string; path: string; body: unknown }[] = [];
  const stdout: string[] = [];

  const outcome = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "true",
      WORKFLOW_RUN_URL: "https://github.com/melodic-software/claude-code-plugins/actions/runs/9001",
      TRIP_JSON: JSON.stringify({
        prNumber: 22430,
        headSha: HEAD_SHA,
        trippedBaseSha: BASE_SHA,
        reason: "ejection-threshold-reached",
        actionableEjectionCount: 2,
        repeatedFailingChecks: ["Test Bash"],
        fileBlockerIssue: true,
        detail: "release PR #22430 reached 2 actionable ejections",
      }),
    },
    {
      github: async (method, apiPath, body) => {
        calls.push({ method, path: apiPath, body });
        if (method === "GET" && apiPath.includes("/issues?")) {
          return [];
        }
        if (method === "POST" && apiPath === `/repos/${REPO}/issues`) {
          return { number: 888, type: { name: "Bug" } };
        }
        return {};
      },
      writeStdout: (text) => stdout.push(text),
    },
  );

  assert.equal(outcome.mode, "tripped");
  assert.equal(outcome.publishResult.action, "created");
  const createCall = calls.find((c) => c.method === "POST" && c.path === `/repos/${REPO}/issues`);
  assert.ok(createCall);
  const createdBody = (createCall.body as { body: string }).body;
  assert.ok(createdBody.includes(renderCircuitBreakerStateMarker(BASE_SHA, HEAD_SHA)));

  const fieldCall = calls.find((c) => c.path.endsWith("/issue-field-values"));
  assert.ok(fieldCall);
  const fieldValues = (fieldCall.body as { issue_field_values: { field_id: number; value: string }[] })
    .issue_field_values;
  assert.equal(fieldValues[0]?.field_id, 48484079);
  assert.equal(fieldValues[0]?.value, "needs-triage");
  assert.equal(JSON.parse(stdout.join("")).mode, "tripped");
});

test("closes both circuit-breaker and stale-release blockers when release/plugins merged cleanly", async () => {
  const closedKeys: string[] = [];
  const outcome = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "false",
      RELEASE_PR_FOUND: "false",
      MAIN_SHA: BASE_SHA,
    },
    {
      github: async (_method, apiPath) => {
        if (apiPath.includes("state=open")) {
          return [];
        }
        if (apiPath.includes("state=closed")) {
          return [{ number: 22430, merged_at: "2026-12-17T12:00:00Z" }];
        }
        return [];
      },
      blockerPublisher: {
        async publishBlocker() {
          throw new Error("should not publish when closing");
        },
        async closeResolvedBlocker(request) {
          closedKeys.push(request.dedupeKey);
          return Object.freeze({
            action: "closed",
            closedIssues: Object.freeze([888]),
            warnings: Object.freeze([]),
          });
        },
      },
      writeStdout: () => {},
    },
  );

  assert.equal(outcome.mode, "closed-resolved");
  assert.deepEqual(closedKeys, [RELEASE_BLOCKER_DEDUPE_KEY, STALE_RELEASE_PR_DEDUPE_KEY]);
});

test("does not close blockers when release/plugins was closed without merging", async () => {
  let closeCalled = false;
  const outcome = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "false",
      RELEASE_PR_FOUND: "false",
    },
    {
      github: async (_method, apiPath) => {
        if (apiPath.includes("state=open")) {
          return [];
        }
        return [{ number: 22430, merged_at: null }];
      },
      blockerPublisher: {
        async publishBlocker() {
          throw new Error("should not publish");
        },
        async closeResolvedBlocker() {
          closeCalled = true;
          return Object.freeze({
            action: "none-open",
            closedIssues: Object.freeze([]),
            warnings: Object.freeze([]),
          });
        },
      },
      writeStdout: () => {},
    },
  );

  assert.equal(outcome.mode, "noop");
  assert.equal(closeCalled, false);
  const rendered = renderReleaseBlockerBody(
    {
      prNumber: 22430,
      headSha: HEAD_SHA,
      trippedBaseSha: BASE_SHA,
      reason: "pr-ci-failure-at-tip",
      actionableEjectionCount: 0,
      repeatedFailingChecks: [],
      fileBlockerIssue: true,
      detail: "ci failed",
    },
    "",
  );
  assert.match(rendered, /pr-ci-failure-at-tip/);
});

test("re-tripping on a new base updates open or reopened blocker body so findOpenReleaseBlocker sees fresh trippedBaseSha", async () => {
  const newBase = "3333333333333333333333333333333333333333";
  const newHead = "4444444444444444444444444444444444444444";
  const marker = blockerDedupeMarker(RELEASE_BLOCKER_DEDUPE_KEY);
  let storedIssue: { number: number; state: string; state_reason?: string; body: string; user: { login: string } } = {
    number: 888,
    state: "closed",
    state_reason: "completed",
    user: { login: "github-actions[bot]" },
    body: `${marker}\n<!-- merge-queue-blocker-fingerprint old -->\n\n${renderCircuitBreakerStateMarker(BASE_SHA, HEAD_SHA)}\n\nOld`,
  };

  const github = async (method: string, apiPath: string, body?: unknown) => {
    if (method === "GET" && apiPath.includes("/issues?")) {
      if (apiPath.includes("state=open") && storedIssue.state !== "open") {
        return [];
      }
      return [storedIssue];
    }
    if (method === "GET" && apiPath.includes("/comments")) {
      return [];
    }
    if (method === "PATCH" && apiPath.endsWith("/issues/888")) {
      const patch = body as { state?: string; body?: string };
      storedIssue = {
        ...storedIssue,
        state: patch.state ?? storedIssue.state,
        body: patch.body ?? storedIssue.body,
      };
    }
    return {};
  };

  const reopened = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "true",
      TRIP_JSON: JSON.stringify({
        prNumber: 22500,
        headSha: newHead,
        trippedBaseSha: newBase,
        reason: "ejection-threshold-reached",
        actionableEjectionCount: 2,
        repeatedFailingChecks: [],
        fileBlockerIssue: true,
        detail: "tripped on new base",
      }),
    },
    { github, writeStdout: () => {} },
  );
  assert.equal(reopened.mode, "tripped");
  assert.equal(reopened.publishResult.action, "reopened");
  assert.equal(storedIssue.state, "open");
  assert.ok(storedIssue.body.includes(renderCircuitBreakerStateMarker(newBase, newHead)));

  const nextBase = "5555555555555555555555555555555555555555";
  const nextHead = "6666666666666666666666666666666666666666";
  const updated = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "true",
      TRIP_JSON: JSON.stringify({
        prNumber: 22500,
        headSha: nextHead,
        trippedBaseSha: nextBase,
        reason: "rebuild-budget-exhausted",
        actionableEjectionCount: 1,
        repeatedFailingChecks: [],
        fileBlockerIssue: true,
        detail: "tripped again on next base",
      }),
    },
    { github, writeStdout: () => {} },
  );
  assert.equal(updated.mode, "tripped");
  assert.equal(updated.publishResult.action, "existing-open");
  assert.ok(storedIssue.body.includes(renderCircuitBreakerStateMarker(nextBase, nextHead)));
});

test("closes resolved blockers even when build already opened a successor release PR, and ignores comment-bumped older merged PRs", async () => {
  const closedKeys: string[] = [];
  const successorOutcome = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "false",
      RELEASE_PR_FOUND: "false",
      MAIN_SHA: BASE_SHA,
    },
    {
      github: async (_method, apiPath) => {
        if (apiPath.includes("state=closed")) {
          return [
            { number: 22430, merged_at: "2026-12-17T12:00:00Z" },
            { number: 22400, merged_at: "2026-12-16T12:00:00Z" },
          ];
        }
        if (apiPath.includes("state=open")) {
          return [{ number: 22510, merged_at: null }];
        }
        return [];
      },
      blockerPublisher: {
        async publishBlocker() {
          throw new Error("should not publish");
        },
        async closeResolvedBlocker(request) {
          closedKeys.push(request.dedupeKey);
          return Object.freeze({
            action: "closed",
            closedIssues: Object.freeze([888]),
            warnings: Object.freeze([]),
          });
        },
      },
      writeStdout: () => {},
    },
  );
  assert.equal(successorOutcome.mode, "closed-resolved");
  assert.deepEqual(closedKeys, [RELEASE_BLOCKER_DEDUPE_KEY, STALE_RELEASE_PR_DEDUPE_KEY]);

  let closedOnAbandoned = false;
  const abandonedOutcome = await runReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: REPO,
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      TRIPPED: "false",
      RELEASE_PR_FOUND: "false",
    },
    {
      github: async (_method, apiPath) => {
        if (apiPath.includes("state=closed")) {
          return [
            { number: 22000, merged_at: "2026-12-01T12:00:00Z" },
            { number: 22430, merged_at: null },
          ];
        }
        return [];
      },
      blockerPublisher: {
        async publishBlocker() {
          throw new Error("should not publish");
        },
        async closeResolvedBlocker() {
          closedOnAbandoned = true;
          return Object.freeze({
            action: "closed",
            closedIssues: Object.freeze([]),
            warnings: Object.freeze([]),
          });
        },
      },
      writeStdout: () => {},
    },
  );
  assert.equal(abandonedOutcome.mode, "noop");
  assert.equal(closedOnAbandoned, false);
});

test("writes human-readable release blocker outcomes to GITHUB_STEP_SUMMARY", async () => {
  const dir = mkdtempSync(join(tmpdir(), "release-blocker-summary-"));
  try {
    const tripSummary = join(dir, "trip.md");
    await runReleaseBlockerCli(
      {
        GITHUB_REPOSITORY: REPO,
        PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
        TRIPPED: "true",
        GITHUB_STEP_SUMMARY: tripSummary,
        TRIP_JSON: JSON.stringify({
          prNumber: 22430,
          headSha: HEAD_SHA,
          trippedBaseSha: BASE_SHA,
          reason: "ejection-threshold-reached",
          actionableEjectionCount: 2,
          repeatedFailingChecks: [],
          fileBlockerIssue: true,
          detail: "tripped",
        }),
      },
      {
        github: async () => [],
        blockerPublisher: {
          async publishBlocker() {
            return Object.freeze({
              action: "created",
              issueNumber: 888,
              locked: true,
              triageDispatched: true,
              warnings: Object.freeze([]),
            });
          },
          async closeResolvedBlocker() {
            throw new Error("unexpected close");
          },
        },
        writeStdout: () => {},
      },
    );
    assert.match(readFileSync(tripSummary, "utf8"), /Blocker issue:\*\* created \(#888\)/u);

    const noopSummary = join(dir, "noop.md");
    await runReleaseBlockerCli(
      {
        GITHUB_REPOSITORY: REPO,
        PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
        TRIPPED: "false",
        GITHUB_STEP_SUMMARY: noopSummary,
      },
      {
        github: async () => [],
        blockerPublisher: {
          async publishBlocker() {
            throw new Error("unexpected publish");
          },
          async closeResolvedBlocker() {
            throw new Error("unexpected close");
          },
        },
        writeStdout: () => {},
      },
    );
    assert.match(readFileSync(noopSummary, "utf8"), /Reason:\*\* `no-blocker-action-needed`/u);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
