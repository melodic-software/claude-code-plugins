// test-scope: .github/capabilities/merge-queue/queue-ref.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import { isMergeQueueBranch, parseMergeQueueBranch } from "./queue-ref.ts";

const SHA_A = "a1b2c3d4e5f60718293a4b5c6d7e8f9012345678";
const SHA_B = "deadbeef0123456789abcdef0123456789abcdef";

test("parseMergeQueueBranch parses standard main merge-queue ref including PR #22430 shape", () => {
  const ref = `gh-readonly-queue/main/pr-22430-${SHA_A}`;
  const parsed = parseMergeQueueBranch(ref);
  assert.deepEqual(parsed, {
    rawRef: ref,
    baseBranch: "main",
    prNumber: 22430,
    baseSha: SHA_A,
  });
  assert.equal(Object.isFrozen(parsed), true);
  assert.equal(isMergeQueueBranch(ref), true);
});

test("parseMergeQueueBranch accepts refs/heads/ prefix and slash-delimited base branches", () => {
  const ref = `refs/heads/gh-readonly-queue/release/v2/pr-42-${SHA_B}`;
  const parsed = parseMergeQueueBranch(ref);
  assert.deepEqual(parsed, {
    rawRef: ref,
    baseBranch: "release/v2",
    prNumber: 42,
    baseSha: SHA_B,
  });
});

test("parseMergeQueueBranch rejects malformed, non-queue, short-SHA, zero-PR, and traversal refs", () => {
  const invalid = [
    "",
    "main",
    "release/plugins",
    `gh-readonly-queue/main/pr-0-${SHA_A}`,
    `gh-readonly-queue/main/pr--1-${SHA_A}`,
    `gh-readonly-queue/main/pr-22430-${SHA_A.slice(0, 39)}`,
    `gh-readonly-queue/main/pr-22430-${SHA_A.toUpperCase()}`,
    `gh-readonly-queue/main/pr-22430-${SHA_A}-extra`,
    `gh-readonly-queue//pr-12-${SHA_A}`,
    `gh-readonly-queue/a//b/pr-12-${SHA_A}`,
    `gh-readonly-queue/main/../etc/pr-12-${SHA_A}`,
    `gh-readonly-queue/main /pr-12-${SHA_A}`,
    `gh-readonly-queue/main\u0007/pr-12-${SHA_A}`,
    `refs/tags/gh-readonly-queue/main/pr-12-${SHA_A}`,
  ];
  for (const ref of invalid) {
    assert.equal(parseMergeQueueBranch(ref), null, `expected null for ${JSON.stringify(ref)}`);
    assert.equal(isMergeQueueBranch(ref), false);
  }
});
