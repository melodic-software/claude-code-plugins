// test-scope: .github/scripts/pr-require-checks/resolve-queue-hold-options.mjs .github/scripts/pr-merge/merge-holds.mjs
import assert from "node:assert/strict";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/github-test-helpers.mjs";
import {
  resolveQueueHoldOptions,
  writeGithubOutputs,
} from "./resolve-queue-hold-options.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "../../..");
const MERGE_HOLDS = path.join(ROOT, ".github/scripts/pr-merge/merge-holds.mjs");
const SHA = "a".repeat(40);
const APP_ID = "42001";

function seedFixture({
  workItemsYaml = "tracker:\n  config:\n    role_labels:\n      human-gated: needs-human\n    merge_hold_labels:\n      - release-freeze\n",
  pipelineYaml = "merge:\n  baseline-file: docs/baselines/perf.json\n  untrusted-removal-bot-hold: true\n",
  actorsJson = JSON.stringify({
    actors: [{ login: "owner-user", id: 1001, kind: "human" }],
  }),
  mergeHoldsSource = null,
  omitMergeHolds = false,
} = {}) {
  const dir = tempDir("resolve-queue-hold-");
  const baseConfig = path.join(dir, "base-config");
  const standardsDir = path.join(dir, "standards");
  mkdirSync(path.join(baseConfig, "docs/conventions"), { recursive: true });
  mkdirSync(path.join(baseConfig, ".github/scripts/pr-merge"), {
    recursive: true,
  });
  mkdirSync(path.join(standardsDir, "components/trusted-actors"), {
    recursive: true,
  });
  if (workItemsYaml !== null) {
    writeFileSync(
      path.join(baseConfig, "docs/conventions/work-items.yaml"),
      workItemsYaml,
    );
  }
  if (pipelineYaml !== null) {
    writeFileSync(
      path.join(baseConfig, "docs/conventions/pr-pipeline.yaml"),
      pipelineYaml,
    );
  }
  if (!omitMergeHolds) {
    const dest = path.join(baseConfig, ".github/scripts/pr-merge/merge-holds.mjs");
    if (mergeHoldsSource === null) {
      copyFileSync(MERGE_HOLDS, dest);
    } else {
      writeFileSync(dest, mergeHoldsSource);
    }
  }
  if (actorsJson !== null) {
    writeFileSync(
      path.join(standardsDir, "components/trusted-actors/trusted-actors.json"),
      actorsJson,
    );
  }
  return { dir, baseConfig, standardsDir };
}

test("resolves hold labels, baseline file, switch value, and active kill switch state", async () => {
  const { baseConfig, standardsDir } = seedFixture();
  const res = await resolveQueueHoldOptions({
    BASE_SHA: SHA,
    BASE_CONFIG: baseConfig,
    STANDARDS_DIR: standardsDir,
    LANES_APP_ID: APP_ID,
    AUTOMATION_LANES_ENABLED: "true",
    AUTOMATION_LANES_REPO_ENABLED: "true",
  });
  assert.equal(res.killSwitchActive, "false");
  assert.deepEqual(res.holdLabels.split(","), [
    "do-not-merge",
    "pr-verify-failed",
    "security: outside-actor",
    "release-freeze",
    "needs-human",
  ]);
  assert.equal(res.options["check-upstream-entries"], true);
  assert.equal(res.options["kill-switch-active"], false);
  assert.equal(res.options["automation-app-id"], Number(APP_ID));
  assert.equal(res.options["require-linked-issue-for-app"], true);
  assert.deepEqual(res.options["baseline-only-files"], [
    "docs/baselines/perf.json",
  ]);
  assert.equal(res.options["check-linked-issue-trust"], true);
  assert.equal(res.options["untrusted-label-pattern"], "untrusted");
  assert.equal(res.options["block-bot-untrusted-removal"], true);
  assert.equal(
    res.options["trusted-actors-file"],
    path.join(standardsDir, "components/trusted-actors/trusted-actors.json"),
  );
});

test("honors untrusted-removal-bot-hold: false and kill switch off-states", async () => {
  const { baseConfig, standardsDir } = seedFixture({
    workItemsYaml: null,
    pipelineYaml: "merge:\n  untrusted-removal-bot-hold: false\n",
  });
  const res = await resolveQueueHoldOptions({
    BASE_SHA: SHA,
    BASE_CONFIG: baseConfig,
    STANDARDS_DIR: standardsDir,
    LANES_APP_ID: APP_ID,
    AUTOMATION_LANES_ENABLED: "true",
    AUTOMATION_LANES_REPO_ENABLED: "false",
  });
  assert.equal(res.killSwitchActive, "true");
  assert.equal(res.options["kill-switch-active"], true);
  assert.equal(res.options["block-bot-untrusted-removal"], false);
  assert.deepEqual(res.options["baseline-only-files"], []);
  assert.ok(res.holdLabels.split(",").includes("needs-human"));
});

test("fails closed on invalid BASE_SHA, missing merge-holds.mjs, missing exports, invalid LANES_APP_ID, or empty actors", async () => {
  const { baseConfig, standardsDir } = seedFixture();
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: "not-a-sha",
        BASE_CONFIG: baseConfig,
        STANDARDS_DIR: standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /not a commit SHA/u,
  );
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: baseConfig,
        STANDARDS_DIR: standardsDir,
        LANES_APP_ID: "abc",
      }),
    /LANES_APP_ID/u,
  );
  const noMod = seedFixture({ omitMergeHolds: true });
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: noMod.baseConfig,
        STANDARDS_DIR: noMod.standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /cannot read merge-holds\.mjs/u,
  );
  const badMod = seedFixture({
    mergeHoldsSource: "export const humanGatedLabel = () => 'needs-human';\n",
  });
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: badMod.baseConfig,
        STANDARDS_DIR: badMod.standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /missing required exports/u,
  );
  const noHumans = seedFixture({
    actorsJson: JSON.stringify({
      actors: [{ login: "bot[bot]", id: 55, kind: "bot" }],
    }),
  });
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: noHumans.baseConfig,
        STANDARDS_DIR: noHumans.standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /no human actor IDs/u,
  );
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: "",
        STANDARDS_DIR: standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /could not read docs\/conventions\/work-items\.yaml/u,
  );
  const badYaml = seedFixture({
    workItemsYaml: "tracker:\n  config: [unclosed\n",
  });
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: badYaml.baseConfig,
        STANDARDS_DIR: badYaml.standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /cannot read the human-gated role label/u,
  );
  const badRoleLabel = seedFixture({
    workItemsYaml:
      "tracker:\n  config:\n    role_labels:\n      human-gated: [1]\n",
  });
  await assert.rejects(
    () =>
      resolveQueueHoldOptions({
        BASE_SHA: SHA,
        BASE_CONFIG: badRoleLabel.baseConfig,
        STANDARDS_DIR: badRoleLabel.standardsDir,
        LANES_APP_ID: APP_ID,
      }),
    /human-gated is not a label/u,
  );
});

test("writeGithubOutputs writes single-line pairs and refuses multiline values", () => {
  const dir = tempDir("gh-out-");
  const out = path.join(dir, "out.txt");
  writeGithubOutputs(out, { "hold-labels": "do-not-merge", "kill-switch-active": "false" });
  assert.equal(
    readFileSync(out, "utf8"),
    "hold-labels=do-not-merge\nkill-switch-active=false\n",
  );
  assert.throws(
    () => writeGithubOutputs(out, { bad: "line1\nline2" }),
    /refusing multiline/u,
  );
});
