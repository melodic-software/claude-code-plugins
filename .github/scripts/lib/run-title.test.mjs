import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import {
  isMergeRiskTitle,
  isPrRefineTitle,
  isPrUnblockTitle,
  mergeRiskTitle,
  PR_MERGE_TITLE,
  PR_UNBLOCK_TITLE,
  PREFIXES,
  prMergeTitle,
  prRefineTitle,
  prUnblockTitle,
} from "./run-title.mjs";

const HEAD = "a".repeat(40);
const runName = (workflow) => /^run-name: (.*)$/m.exec(readFileSync(new URL(`../../workflows/${workflow}`, import.meta.url), "utf8"))?.[1];

const UNBLOCK_ACTIVITIES = ["resolve-conflicts", "address-feedback", "review-dependency", "fix-ci", "sync-shared-copies", "fix-test-scope"];
const UNBLOCK_SPLIT = [
  "pr-unblock-resolve-conflicts.yml",
  "pr-unblock-address-feedback.yml",
  "pr-unblock-review-dependency.yml",
  "pr-unblock-fix-ci.yml",
  "pr-unblock-sync-shared-copies.yml",
  "pr-unblock-fix-test-scope.yml",
];

test("each prefix is letters, spaces and dashes, so it reads as itself inside a pattern, and no two workflows share one but pr-unblock.yml's six activity files", () => {
  const all = Object.entries(PREFIXES)
    .filter(([workflow]) => !UNBLOCK_SPLIT.includes(workflow))
    .flatMap(([, prefixes]) => prefixes);
  for (const prefix of Object.values(PREFIXES).flat()) assert.match(prefix, /^[A-Za-z][A-Za-z -]*[A-Za-z]$/);
  assert.equal(new Set(all).size, all.length);
  for (const workflow of UNBLOCK_SPLIT) assert.deepEqual(PREFIXES[workflow], PREFIXES["pr-unblock.yml"], workflow);
});

test("each pr-unblock activity file's run-name is the title pr-unblock.yml writes for that activity", () => {
  UNBLOCK_ACTIVITIES.forEach((activity, i) => {
    assert.equal(runName(UNBLOCK_SPLIT[i]), `"${prUnblockTitle(activity, "${{ inputs.pr-number }}")}"`);
    assert.deepEqual(PR_UNBLOCK_TITLE.exec(prUnblockTitle(activity, 7923))?.slice(1), [activity, "7923"]);
  });
});

test("each workflow's run-name writes what its builder builds", () => {
  assert.equal(runName("pr-merge.yml"), `"\${{ inputs.pr && format('${prMergeTitle("{0}")}', inputs.pr) || '' }}"`);
  assert.equal(
    runName("pr-rate-merge-risk.yml"),
    `"${mergeRiskTitle("${{ github.event.workflow_run.pull_requests[0].number || 'none' }}", "${{ github.event.workflow_run.head_sha }}")}"`,
  );
  assert.equal(runName("pr-refine.yml"), `"${prRefineTitle("${{ inputs.activity }}", "${{ inputs.pr-number }}")}"`);
  assert.equal(runName("pr-unblock.yml"), `"${prUnblockTitle("${{ inputs.activity }}", "${{ inputs.pr-number }}")}"`);
});

test("pr-merge.yml: the capture is the input as given, and a near miss reads as no dispatch", () => {
  assert.equal(PR_MERGE_TITLE.exec("pr-merge: arm #42"), null);
  assert.equal(PR_MERGE_TITLE.exec("PR Merge: arm #42")?.[1], "42");
  assert.equal(PR_MERGE_TITLE.exec("PR Merge: arm #4\n2")?.[1], "4\n2");
  for (const near of ["PR Merge", "pr-merge", "Pr Merge: arm #42", "pr merge: arm #42", "PR MERGE: arm #42", "PR Unblock: arm #42", "PR Merge: arm 42", "x PR Merge: arm #42"]) {
    assert.equal(PR_MERGE_TITLE.exec(near), null, near);
  }
  assert.equal(prMergeTitle(PR_MERGE_TITLE.exec(prMergeTitle(42))[1]), prMergeTitle(42));
});

test("pr-rate-merge-risk.yml: the title matches its PR and head, and nothing else", () => {
  assert.equal(isMergeRiskTitle(`merge-risk #7 ${HEAD}`, 7, HEAD), false);
  assert.ok(isMergeRiskTitle(`PR Rate Merge Risk #7 ${HEAD}`, 7, HEAD));
  assert.ok(isMergeRiskTitle(mergeRiskTitle(7, HEAD), 7, HEAD));
  for (const near of [`pr rate merge risk #7 ${HEAD}`, `Merge-Risk #7 ${HEAD}`, `PR Refine #7 ${HEAD}`, `PR Rate Merge Risk 7 ${HEAD}`, `PR Rate Merge Risk #8 ${HEAD}`, undefined]) {
    assert.equal(isMergeRiskTitle(near, 7, HEAD), false, near);
  }
});

test("pr-refine.yml: the title matches its activity and PR, and nothing else", () => {
  assert.equal(isPrRefineTitle("pr-refine fix-docs #7", "fix-docs", 7), false);
  assert.ok(isPrRefineTitle("PR Refine fix-docs #7", "fix-docs", 7));
  assert.ok(isPrRefineTitle(prRefineTitle("fix-docs", 7), "fix-docs", 7));
  for (const near of ["pr refine fix-docs #7", "PR REFINE fix-docs #7", "PR Unblock fix-docs #7", "PR Refine fix-docs 7", "PR Refine fix-marker #7"]) {
    assert.equal(isPrRefineTitle(near, "fix-docs", 7), false, near);
  }
});

test("pr-unblock.yml: the title matches and parses to the activity and PR, and a near miss does neither", () => {
  const title = "PR Unblock resolve-conflicts #9";
  assert.ok(isPrUnblockTitle(title, "resolve-conflicts", 9));
  assert.ok(isPrUnblockTitle("PR Unblock fix-ci #5", "fix-ci", 5));
  assert.deepEqual(PR_UNBLOCK_TITLE.exec(title)?.slice(1), ["resolve-conflicts", "9"]);
  const [, activity, number] = PR_UNBLOCK_TITLE.exec(prUnblockTitle("address-feedback", 42));
  assert.equal(prUnblockTitle(activity, number), prUnblockTitle("address-feedback", 42));
  for (const near of ["pr unblock fix-ci #9", "Pr Unblock fix-ci #9", "PR Refine fix-ci #9", "pr-unblock fix-ci #9", "PR Unblock fix-ci 9", "PR Unblock fix-ci #09", "PR Unblock Fix-CI #9", "PR Unblock fix-ci #9 "]) {
    assert.equal(PR_UNBLOCK_TITLE.exec(near), null, near);
    assert.equal(isPrUnblockTitle(near, "fix-ci", 9), false, near);
  }
});
