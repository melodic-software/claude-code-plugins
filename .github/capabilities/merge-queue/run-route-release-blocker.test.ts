// test-scope: .github/capabilities/merge-queue/run-route-release-blocker.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/capabilities/merge-queue/config.ts .github/scripts/lib/github-client.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml .github/scripts/lib/step-runtime.mjs .github/scripts/lib/github-request-core.mjs .github/scripts/lib/retry-core.mjs
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import type { BlockerIssuePort } from "./blocker-issue-publisher.ts";
import { parseRoutePayload, runRouteReleaseBlockerCli } from "./run-route-release-blocker.ts";

type PublishRequest = Parameters<BlockerIssuePort["publishBlocker"]>[0];
type BlockerPolicy = Parameters<BlockerIssuePort["publishBlocker"]>[1];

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

test("dispatches release-publish-plugins.yml with action=merge for release/plugins ejections", async () => {
  const calls: { method: string; path: string; body: unknown }[] = [];
  const stdout: string[] = [];
  const result = await runRouteReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      ROUTE_JSON: JSON.stringify({
        prNumber: 22430,
        headBranch: "release/plugins",
        headSha: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        failedRunId: 50079927212,
        failedHeadSha: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        removalReason: "failed_checks",
        failingCheckNames: ["Test Bash"],
        detail: "owned branch release/plugins was ejected",
      }),
    },
    {
      github: async (method, apiPath, body) => {
        calls.push({ method, path: apiPath, body });
        return null;
      },
      writeStdout: (text) => stdout.push(text),
    },
  );

  assert.equal(result.action, "dispatched-release-workflow");
  assert.equal(calls.length, 1);
  const [dispatch] = calls;
  assert.ok(dispatch);
  assert.equal(dispatch.method, "POST");
  assert.equal(
    dispatch.path,
    "/repos/melodic-software/claude-code-plugins/actions/workflows/release-publish-plugins.yml/dispatches",
  );
  assert.deepEqual(dispatch.body, { ref: "main", inputs: { action: "merge" } });
  assert.equal(JSON.parse(stdout.join("")).workflow, "release-publish-plugins.yml");
});

test("publishes blocker issue with YAML-configured policy for non-release owned branches", async () => {
  const captured: { request: PublishRequest; policy: BlockerPolicy }[] = [];
  const blockerPublisher: BlockerIssuePort = {
    async publishBlocker(request, policy) {
      captured.push({ request, policy });
      return Object.freeze({
        action: "created",
        issueNumber: 555,
        locked: true,
        triageDispatched: true,
        warnings: Object.freeze([]),
      });
    },
    async closeResolvedBlocker() {
      return Object.freeze({
        action: "none-open",
        closedIssues: Object.freeze([]),
        warnings: Object.freeze([]),
      });
    },
  };
  const result = await runRouteReleaseBlockerCli(
    {
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
      WR_RUN_URL: "https://github.com/melodic-software/claude-code-plugins/actions/runs/999",
      ROUTE_JSON: JSON.stringify({
        prNumber: 22450,
        headBranch: "chore/standards-sync",
        headSha: "cccccccccccccccccccccccccccccccccccccccc",
        failedRunId: 999,
        failedHeadSha: "dddddddddddddddddddddddddddddddddddddddd",
        removalReason: "failed_checks",
        failingCheckNames: ["Lint Repo"],
        detail: "owned sync branch ejected",
      }),
    },
    {
      blockerPublisher,
      writeStdout: () => {},
    },
  );

  assert.equal(result.action, "published-blocker");
  assert.equal(captured.length, 1);
  const [publication] = captured;
  assert.ok(publication);
  assert.equal(publication.request.dedupeKey, "owned-branch-ejection:chore/standards-sync");
  assert.equal(publication.policy.bypassLabel, "");
  assert.match(publication.request.body, /Lint Repo/);
  assert.throws(() => parseRoutePayload("{}"), /prNumber/);
});
