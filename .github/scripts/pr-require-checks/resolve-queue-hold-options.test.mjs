// test-scope: .github/scripts/pr-require-checks/resolve-queue-hold-options.mjs .github/scripts/pr-require-checks/merge-group-exit.mjs .github/workflows/pr-require-checks.yml .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/hold-path-classes.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/github-test-helpers.mjs";
import { PULL_REQUEST_ANSWERS } from "./pull-request-answers.fixture.mjs";
import {
  resolveQueueHoldOptions,
  resolveQueueHoldOutputs,
  writeGithubOutputs,
} from "./resolve-queue-hold-options.mjs";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, "../../..");
const WORKFLOW = path.join(ROOT, ".github/workflows/pr-require-checks.yml");
const MERGE_HOLDS = path.join(ROOT, ".github/scripts/pr-merge/merge-holds.mjs");
const HOLD_PATH_CLASSES = path.join(ROOT, ".github/scripts/pr-merge/hold-path-classes.json");
const SHA = "a".repeat(40);
const APP_ID = "42001";

function seedFixture({
  workItemsYaml = "tracker:\n  config:\n    role_labels:\n      human-gated: needs-human\n    merge_hold_labels:\n      - release-freeze\n",
  pipelineYaml = "merge:\n  baseline-file: docs/baselines/perf.json\n  untrusted-removal-bot-hold: true\n",
  home = "config",
  legacyWorkItemsYaml = null,
  legacyPipelineYaml = null,
  actorsJson = JSON.stringify({
    actors: [{ login: "owner-user", id: 1001, kind: "human" }],
  }),
  mergeHoldsSource = null,
  omitMergeHolds = false,
} = {}) {
  const dir = tempDir("resolve-queue-hold-");
  const baseConfig = path.join(dir, "base-config");
  const standardsDir = path.join(dir, "standards");
  mkdirSync(path.join(baseConfig, home), { recursive: true });
  mkdirSync(path.join(baseConfig, ".github/scripts/pr-merge"), {
    recursive: true,
  });
  mkdirSync(path.join(standardsDir, "components/trusted-actors"), {
    recursive: true,
  });
  if (workItemsYaml !== null) {
    writeFileSync(path.join(baseConfig, home, "work-items.yaml"), workItemsYaml);
  }
  if (pipelineYaml !== null) {
    writeFileSync(path.join(baseConfig, home, "pr-pipeline.yaml"), pipelineYaml);
  }
  if (legacyWorkItemsYaml !== null || legacyPipelineYaml !== null) {
    mkdirSync(path.join(baseConfig, "docs/conventions"), { recursive: true });
    if (legacyWorkItemsYaml !== null) {
      writeFileSync(
        path.join(baseConfig, "docs/conventions/work-items.yaml"),
        legacyWorkItemsYaml,
      );
    }
    if (legacyPipelineYaml !== null) {
      writeFileSync(
        path.join(baseConfig, "docs/conventions/pr-pipeline.yaml"),
        legacyPipelineYaml,
      );
    }
  }
  if (!omitMergeHolds) {
    const dest = path.join(baseConfig, ".github/scripts/pr-merge/merge-holds.mjs");
    if (mergeHoldsSource === null) {
      copyFileSync(MERGE_HOLDS, dest);
      copyFileSync(
        HOLD_PATH_CLASSES,
        path.join(baseConfig, ".github/scripts/pr-merge/hold-path-classes.json"),
      );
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
  assert.deepEqual(res.options["baseline-only-files"], ["docs/baselines/perf.json"]);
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

test("falls back to docs/conventions/ when config/ is absent", async () => {
  const { baseConfig, standardsDir } = seedFixture({ home: "docs/conventions" });
  const res = await resolveQueueHoldOptions({
    BASE_SHA: SHA,
    BASE_CONFIG: baseConfig,
    STANDARDS_DIR: standardsDir,
    LANES_APP_ID: APP_ID,
    AUTOMATION_LANES_ENABLED: "true",
    AUTOMATION_LANES_REPO_ENABLED: "true",
  });
  assert.ok(res.holdLabels.split(",").includes("release-freeze"));
  assert.deepEqual(res.options["baseline-only-files"], ["docs/baselines/perf.json"]);
});

test("prefers config/ over docs/conventions/ when both exist", async () => {
  const { baseConfig, standardsDir } = seedFixture({
    workItemsYaml:
      "tracker:\n  config:\n    role_labels:\n      human-gated: config-human\n    merge_hold_labels:\n      - config-freeze\n",
    pipelineYaml: "merge:\n  baseline-file: config-baseline.json\n",
    legacyWorkItemsYaml:
      "tracker:\n  config:\n    role_labels:\n      human-gated: legacy-human\n    merge_hold_labels:\n      - legacy-freeze\n",
    legacyPipelineYaml: "merge:\n  baseline-file: legacy-baseline.json\n",
  });
  const res = await resolveQueueHoldOptions({
    BASE_SHA: SHA,
    BASE_CONFIG: baseConfig,
    STANDARDS_DIR: standardsDir,
    LANES_APP_ID: APP_ID,
    AUTOMATION_LANES_ENABLED: "true",
    AUTOMATION_LANES_REPO_ENABLED: "true",
  });
  const labels = res.holdLabels.split(",");
  assert.ok(labels.includes("config-freeze"));
  assert.ok(labels.includes("config-human"));
  assert.ok(!labels.includes("legacy-freeze"));
  assert.deepEqual(res.options["baseline-only-files"], ["config-baseline.json"]);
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
    /could not read config\/work-items\.yaml/u,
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
    workItemsYaml: "tracker:\n  config:\n    role_labels:\n      human-gated: [1]\n",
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

test("the hold check is skipped only when GitHub says that the merge group's pull request left the queue", async () => {
  const { baseConfig, standardsDir } = seedFixture();
  const resolve = async (queryPullRequestState) => {
    const log = [];
    const outputs = await resolveQueueHoldOutputs(
      {
        GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
        GITHUB_REF: `refs/heads/gh-readonly-queue/main/pr-20-${SHA}`,
        BASE_SHA: SHA,
        BASE_CONFIG: baseConfig,
        STANDARDS_DIR: standardsDir,
        LANES_APP_ID: APP_ID,
      },
      { log: (line) => log.push(line), queryPullRequestState },
    );
    return { outputs, log };
  };

  for (const [answer, exit] of [
    [PULL_REQUEST_ANSWERS.merged, "#20 is already merged"],
    [PULL_REQUEST_ANSWERS.removed, "#20 is no longer in the merge queue"],
  ]) {
    const { outputs, log } = await resolve(() => answer);
    assert.deepEqual(outputs, { "merge-group-exit": exit });
    assert.deepEqual(log, [
      `::notice::${exit}, so this merge group has nothing left to hold back.`,
    ]);
  }

  const { outputs: queued } = await resolve(() => PULL_REQUEST_ANSWERS.queued);
  assert.equal(queued["merge-group-exit"], "");
  assert.match(queued["hold-labels"], /do-not-merge/u);

  for (const unreadable of [
    () => PULL_REQUEST_ANSWERS.unknown,
    () => ({ ...PULL_REQUEST_ANSWERS.merged, errors: [{ message: "boom" }] }),
    () => ({ data: { repository: { pullRequest: { state: "MERGED" } } } }),
    () => {
      throw new Error("network down");
    },
  ]) {
    const { outputs, log } = await resolve(unreadable);
    assert.deepEqual(outputs, queued);
    assert.match(log.join("\n"), /queue checks run as usual/u);
  }
});

test("the step reads the pull request through gh and writes one output when the group is gone", () => {
  const dir = tempDir("hold-step-");
  const outputs = path.join(dir, "outputs");
  const calls = path.join(dir, "calls");
  writeFileSync(
    path.join(dir, "gh"),
    `#!/usr/bin/env bash\nprintf '%s\\n' "$@" >"${calls}"\nprintf '%s' '${JSON.stringify(PULL_REQUEST_ANSWERS.merged)}'\n`,
    { mode: 0o755 },
  );
  execFileSync(process.execPath, [path.join(HERE, "resolve-queue-hold-options.mjs")], {
    env: {
      PATH: `${dir}${path.delimiter}${process.env.PATH}`,
      GITHUB_REPOSITORY: "melodic-software/claude-code-plugins",
      GITHUB_REF: `refs/heads/gh-readonly-queue/main/pr-20-${SHA}`,
      GITHUB_OUTPUT: outputs,
    },
  });
  assert.equal(readFileSync(outputs, "utf8"), "merge-group-exit=#20 is already merged\n");
  assert.match(
    readFileSync(calls, "utf8"),
    /-f\no=melodic-software\n-f\nr=claude-code-plugins\n-F\nn=20\n/u,
  );
});

test("writeGithubOutputs writes single-line pairs and refuses multiline values", () => {
  const dir = tempDir("gh-out-");
  const out = path.join(dir, "out.txt");
  writeGithubOutputs(out, { "hold-labels": "do-not-merge", "kill-switch-active": "false" });
  assert.equal(readFileSync(out, "utf8"), "hold-labels=do-not-merge\nkill-switch-active=false\n");
  assert.throws(() => writeGithubOutputs(out, { bad: "line1\nline2" }), /refusing multiline/u);
});

test("pr-require-checks.yml wires check-queue-holds@main and kill-switch pin check before Aggregate lane results", () => {
  const wf = readFileSync(WORKFLOW, "utf8");
  const ciStatus = wf.slice(wf.indexOf("\n  ci-status:\n"));
  assert.match(ciStatus, /issues: read/u);
  assert.match(ciStatus, /LANES_APP_ID:\s*\$\{\{\s*vars\.AUTOMATION_LANES_APP_SENDER_ID\s*\}\}/u);
  const baseCfgIdx = ciStatus.indexOf("- name: Check out the base commit's hold config");
  const standardsIdx = ciStatus.indexOf("- name: Check out the run's standards commit");
  const resolveIdx = ciStatus.indexOf("- name: Resolve merge-group hold options");
  const holdIdx = ciStatus.indexOf("- name: Fail a queued pull request carrying a hold label");
  const pinIdx = ciStatus.indexOf(
    "- name: Fail a lanes-armed pull request when the kill switch is on",
  );
  const aggIdx = ciStatus.indexOf("- name: Aggregate lane results");
  assert.ok(
    baseCfgIdx > 0 &&
      baseCfgIdx < standardsIdx &&
      standardsIdx < resolveIdx &&
      resolveIdx < holdIdx &&
      holdIdx < pinIdx &&
      pinIdx < aggIdx,
    "merge-group hold steps must precede Aggregate lane results in ci-status",
  );

  const baseCfgBlock = ciStatus.slice(baseCfgIdx, standardsIdx);
  assert.match(
    baseCfgBlock,
    /if:\s*\$\{\{\s*!cancelled\(\)\s*&&\s*github\.event_name == 'merge_group'\s*\}\}/u,
  );
  assert.doesNotMatch(baseCfgBlock, /continue-on-error:\s*true/u);

  const resolveBlock = ciStatus.slice(resolveIdx, holdIdx);
  assert.match(resolveBlock, /id:\s*hold_options/u);
  assert.match(resolveBlock, /if:\s*github\.event_name == 'merge_group'/u);
  assert.match(resolveBlock, /resolve-queue-hold-options\.mjs/u);
  assert.match(resolveBlock, /GH_TOKEN:\s*\$\{\{\s*github\.token\s*\}\}/u);
  assert.doesNotMatch(resolveBlock, /continue-on-error:\s*true/u);

  const holdBlock = ciStatus.slice(holdIdx, pinIdx);
  assert.match(holdBlock, /id:\s*queue_holds/u);
  assert.match(
    holdBlock,
    /if:\s*github\.event_name == 'merge_group' && steps\.hold_options\.outputs\.merge-group-exit == ''\n/u,
  );
  assert.match(
    holdBlock,
    /uses:\s*melodic-software\/ci-workflows\/\.github\/actions\/pr-require-checks\/check-queue-holds@main/u,
  );
  assert.match(
    holdBlock,
    /hold-labels:\s*\$\{\{\s*steps\.hold_options\.outputs\.hold-labels\s*\}\}/u,
  );
  assert.match(
    holdBlock,
    /options-json:\s*\$\{\{\s*steps\.hold_options\.outputs\.options-json\s*\}\}/u,
  );
  assert.doesNotMatch(holdBlock, /continue-on-error:\s*true/u);

  const pinBlock = ciStatus.slice(pinIdx, aggIdx);
  assert.match(
    pinBlock,
    /if:\s*github\.event_name == 'merge_group' && steps\.hold_options\.outputs\.merge-group-exit == '' && steps\.hold_options\.outputs\.kill-switch-active == 'true'/u,
  );
  assert.match(
    pinBlock,
    /CHECKED_PRS:\s*\$\{\{\s*steps\.queue_holds\.outputs\.checked-prs\s*\}\}/u,
  );
  assert.match(pinBlock, /check-kill-switch-pins\.mjs/u);
  assert.doesNotMatch(pinBlock, /continue-on-error:\s*true/u);
});
