// test-scope: .github/capabilities/plugin-release/run-circuit-breaker.ts .github/capabilities/plugin-release/circuit-breaker.ts .github/capabilities/merge-queue/config.ts .github/capabilities/merge-queue/blocker-issue-publisher.ts .github/capabilities/merge-queue/github-queue-reader.ts .github/scripts/lib/github-client.mjs .github/actions/log-api-budget/rate-guard.mjs lib/yaml-subset.mjs docs/conventions/pr-pipeline.yaml
import assert from "node:assert/strict";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { blockerDedupeMarker } from "../merge-queue/blocker-issue-publisher.ts";
import {
  RELEASE_BLOCKER_DEDUPE_KEY,
  evaluateCircuitBreakerCli,
  evaluateQueueHeadGuard,
  findOpenReleaseBlocker,
  parseCircuitBreakerStateMarker,
  renderCircuitBreakerStateMarker,
  runCircuitBreakerCommand,
} from "./run-circuit-breaker.ts";

const PIPELINE_YAML_PATH = fileURLToPath(
  new URL("../../../docs/conventions/pr-pipeline.yaml", import.meta.url),
);

const BASE_SHA = "1111111111111111111111111111111111111111";
const NEW_MAIN_SHA = "2222222222222222222222222222222222222222";
const HEAD_SHA = "3333333333333333333333333333333333333333";

test("state marker round-trips and findOpenReleaseBlocker locates latest open bot blocker", async () => {
  const marker = renderCircuitBreakerStateMarker(BASE_SHA, HEAD_SHA);
  assert.deepEqual(parseCircuitBreakerStateMarker(`intro\n${marker}\noutro`), {
    trippedBaseSha: BASE_SHA,
    trippedHeadSha: HEAD_SHA,
  });
  assert.equal(parseCircuitBreakerStateMarker("no marker here"), null);

  const dedupe = blockerDedupeMarker(RELEASE_BLOCKER_DEDUPE_KEY);
  const blocker = await findOpenReleaseBlocker(
    async () => [
      {
        number: 10,
        user: { login: "someone-else" },
        body: `${dedupe}\n${marker}`,
      },
      {
        number: 12,
        user: { login: "github-actions[bot]" },
        body: `${dedupe}\n\n${marker}`,
      },
    ],
    "melodic-software/claude-code-plugins",
  );
  assert.deepEqual(blocker, {
    issueNumber: 12,
    trippedBaseSha: BASE_SHA,
    trippedHeadSha: HEAD_SHA,
  });
});

test("evaluateCircuitBreakerCli reads live YAML, trips on 2 ejections, holds on active blocker, and resumes on main advance", async () => {
  const tripped = await evaluateCircuitBreakerCli(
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
    { activeBlocker: null },
  );
  assert.equal(tripped.action, "trip-blocker");
  assert.equal(tripped.reason, "ejection-threshold-reached");

  const held = await evaluateCircuitBreakerCli(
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
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH,
    },
    {
      github: async () => [
        {
          number: 777,
          user: { login: "github-actions[bot]" },
          body: `${blockerDedupeMarker(RELEASE_BLOCKER_DEDUPE_KEY)}\n${renderCircuitBreakerStateMarker(BASE_SHA, HEAD_SHA)}`,
        },
      ],
    },
  );
  assert.equal(held.action, "hold-waiting-for-main");
  assert.equal(held.reason, "blocker-active-for-base");

  const resumed = await evaluateCircuitBreakerCli(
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
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
    {
      activeBlocker: { issueNumber: 777, trippedBaseSha: BASE_SHA, trippedHeadSha: HEAD_SHA },
    },
  );
  assert.equal(resumed.action, "resume");
  assert.equal(resumed.reason, "main-advanced");
});

test("evaluateQueueHeadGuard and CLI check-queue-head block re-enqueue once ejection threshold is reached", async () => {
  const allowed = evaluateQueueHeadGuard(
    {
      headSha: HEAD_SHA,
      ejectionsOnHead: [
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T01:00:00Z" },
      ],
    },
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
  );
  assert.equal(allowed.allow, true);
  assert.equal(allowed.actionableEjectionCount, 1);

  const stdout: string[] = [];
  const code = await runCircuitBreakerCommand(
    "check-queue-head",
    JSON.stringify({
      headSha: HEAD_SHA,
      ejectionsOnHead: [
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T01:00:00Z" },
        { reason: "failed_checks", beforeCommitOid: HEAD_SHA, createdAt: "2026-12-17T02:00:00Z" },
      ],
    }),
    { PIPELINE_CONFIG_FILE: PIPELINE_YAML_PATH },
    { writeStdout: (text) => stdout.push(text) },
  );
  assert.equal(code, 0);
  const blocked = JSON.parse(stdout.join("")) as { allow: boolean; reason: string };
  assert.equal(blocked.allow, false);
  assert.equal(blocked.reason, "ejection-threshold-reached");
});
