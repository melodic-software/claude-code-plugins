// test-scope: .github/scripts/pr-require-checks/check-kill-switch-pins.mjs .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/hold-path-classes.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { copyFileSync, mkdirSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { checkKillSwitchPins, parseCheckedPrs } from "./check-kill-switch-pins.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "../../..");
const MERGE_HOLDS = path.join(ROOT, ".github/scripts/pr-merge/merge-holds.mjs");
const HOLD_PATH_CLASSES = path.join(ROOT, ".github/scripts/pr-merge/hold-path-classes.json");
const SHA = "b".repeat(40);
const APP_ID = "42001";

function seedBaseConfig() {
  const dir = tempDir("kill-switch-pins-");
  const baseConfig = path.join(dir, "base-config");
  mkdirSync(path.join(baseConfig, ".github/scripts/pr-merge"), {
    recursive: true,
  });
  copyFileSync(MERGE_HOLDS, path.join(baseConfig, ".github/scripts/pr-merge/merge-holds.mjs"));
  copyFileSync(
    HOLD_PATH_CLASSES,
    path.join(baseConfig, ".github/scripts/pr-merge/hold-path-classes.json"),
  );
  return baseConfig;
}

test("skips without API calls when both kill switch flags are true", async () => {
  let called = 0;
  const result = await checkKillSwitchPins(
    {
      AUTOMATION_LANES_ENABLED: "true",
      AUTOMATION_LANES_REPO_ENABLED: "true",
    },
    {
      readComments() {
        called += 1;
        return [];
      },
    },
  );
  assert.deepEqual(result, { checked: [], skipped: true });
  assert.equal(called, 0);
});

test("passes a queued PR with no lanes pin comment when kill switch is on", async () => {
  const baseConfig = seedBaseConfig();
  const seen = [];
  const result = await checkKillSwitchPins(
    {
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      BASE_SHA: SHA,
      BASE_CONFIG: baseConfig,
      LANES_APP_ID: APP_ID,
      AUTOMATION_LANES_ENABLED: "false",
      AUTOMATION_LANES_REPO_ENABLED: "true",
      CHECKED_PRS: "101,102",
    },
    {
      readComments(_repo, pr) {
        seen.push(pr);
        return [
          {
            id: 1,
            created_at: "2026-12-01T00:00:00Z",
            user: { id: 1001, login: "human", type: "User" },
            body: "looks good",
          },
        ];
      },
    },
  );
  assert.deepEqual(seen, [101, 102]);
  assert.deepEqual(result, { checked: [101, 102], skipped: false });
});

test("fails closed when a queued PR carries a newest lanes-armed pin comment and kill switch is on", async () => {
  const baseConfig = seedBaseConfig();
  await assert.rejects(
    () =>
      checkKillSwitchPins(
        {
          GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
          BASE_SHA: SHA,
          BASE_CONFIG: baseConfig,
          LANES_APP_ID: APP_ID,
          AUTOMATION_LANES_ENABLED: "true",
          AUTOMATION_LANES_REPO_ENABLED: "false",
          CHECKED_PRS: "101",
        },
        {
          readComments() {
            return [
              {
                id: 9,
                created_at: "2026-12-01T00:00:00Z",
                user: { id: Number(APP_ID), login: "melodic-automation-lanes[bot]", type: "Bot" },
                body: `<!-- babysit-merge-pin sha=${SHA} -->\npinned`,
              },
            ];
          },
        },
      ),
    /the lanes kill switch is on.*armed this pull request/u,
  );
});

test("fails closed when CHECKED_PRS is invalid or comments cannot be read", async () => {
  assert.throws(() => parseCheckedPrs(""), /empty or invalid/u);
  assert.throws(() => parseCheckedPrs("12,bad"), /empty or invalid/u);
  const baseConfig = seedBaseConfig();
  await assert.rejects(
    () =>
      checkKillSwitchPins(
        {
          GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
          BASE_SHA: SHA,
          BASE_CONFIG: baseConfig,
          LANES_APP_ID: APP_ID,
          AUTOMATION_LANES_ENABLED: "false",
          AUTOMATION_LANES_REPO_ENABLED: "false",
          CHECKED_PRS: "55",
        },
        {
          readComments() {
            throw new Error("network down");
          },
        },
      ),
    /#55: the lanes kill switch is on and PR comments could not be read/u,
  );
});
