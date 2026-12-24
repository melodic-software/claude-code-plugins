import assert from "node:assert/strict";
import { test } from "node:test";

import {
  isMergeRiskTitle,
  isPrUnblockTitle,
  mergeRiskTitle,
  PR_UNBLOCK_TITLE,
  PREFIXES,
  prUnblockTitle,
} from "./run-title.mjs";

const HEAD = "a".repeat(40);

const UNBLOCK_SPLIT = [
  "pr-unblock-resolve-conflicts.yml",
  "pr-unblock-address-feedback.yml",
  "pr-unblock-review-dependency.yml",
  "pr-unblock-fix-ci.yml",
  "pr-unblock-sync-shared-copies.yml",
  "pr-unblock-fix-test-scope.yml",
];

test("each prefix is letters, spaces and dashes, so it reads as itself inside a pattern, and no two workflows share one but the six pr-unblock activity files", () => {
  const all = Object.entries(PREFIXES)
    .filter(([workflow]) => !UNBLOCK_SPLIT.includes(workflow))
    .flatMap(([, prefixes]) => prefixes);
  for (const prefix of Object.values(PREFIXES).flat())
    assert.match(prefix, /^[A-Za-z][A-Za-z -]*[A-Za-z]$/);
  assert.equal(new Set(all).size, all.length);
  assert.equal(PREFIXES["pr-unblock.yml"], undefined, "the retired pr-unblock.yml has no prefix");
  assert.equal(
    PREFIXES["on-pull-request-merge.yml"],
    undefined,
    "on-pull-request-merge.yml sets no custom run-name prefix",
  );
  for (const workflow of UNBLOCK_SPLIT)
    assert.deepEqual(PREFIXES[workflow], ["PR Unblock"], workflow);
});

test("pr-rate-merge-risk.yml: the title matches its PR and head, and nothing else", () => {
  assert.equal(isMergeRiskTitle(`merge-risk #7 ${HEAD}`, 7, HEAD), false);
  assert.ok(isMergeRiskTitle(`PR Rate Merge Risk #7 ${HEAD}`, 7, HEAD));
  assert.ok(isMergeRiskTitle(mergeRiskTitle(7, HEAD), 7, HEAD));
  for (const near of [
    `pr rate merge risk #7 ${HEAD}`,
    `Merge-Risk #7 ${HEAD}`,
    `PR Unblock #7 ${HEAD}`,
    `PR Rate Merge Risk 7 ${HEAD}`,
    `PR Rate Merge Risk #8 ${HEAD}`,
    undefined,
  ]) {
    assert.equal(isMergeRiskTitle(near, 7, HEAD), false, near);
  }
});

test("pr-unblock-<activity>.yml: the title matches and parses to the activity and PR, and a near miss does neither", () => {
  const title = "PR Unblock resolve-conflicts #9";
  assert.ok(isPrUnblockTitle(title, "resolve-conflicts", 9));
  assert.ok(isPrUnblockTitle("PR Unblock fix-ci #5", "fix-ci", 5));
  assert.deepEqual(PR_UNBLOCK_TITLE.exec(title)?.slice(1), ["resolve-conflicts", "9"]);
  const [, activity, number] = PR_UNBLOCK_TITLE.exec(prUnblockTitle("address-feedback", 42));
  assert.equal(prUnblockTitle(activity, number), prUnblockTitle("address-feedback", 42));
  for (const near of [
    "pr unblock fix-ci #9",
    "Pr Unblock fix-ci #9",
    "PR Merge fix-ci #9",
    "pr-unblock fix-ci #9",
    "PR Unblock fix-ci 9",
    "PR Unblock fix-ci #09",
    "PR Unblock Fix-CI #9",
    "PR Unblock fix-ci #9 ",
  ]) {
    assert.equal(PR_UNBLOCK_TITLE.exec(near), null, near);
    assert.equal(isPrUnblockTitle(near, "fix-ci", 9), false, near);
  }
});
