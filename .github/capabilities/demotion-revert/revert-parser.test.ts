// test-scope: .github/capabilities/demotion-revert/revert-parser.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  parseRevertReferences,
  scanCommitForReverts,
  selectFreshReverts,
} from "./revert-parser.ts";

const SHA1 = "1111111111111111111111111111111111111111";
const SHA2 = "2222222222222222222222222222222222222222";
const TARGET = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";

test("parseRevertReferences matches GitHub revert subjects with or without merge PR suffix", () => {
  assert.deepEqual(parseRevertReferences('Revert "feat: add thing (#42)"', "o/r").prNumbers, [42]);
  assert.deepEqual(
    parseRevertReferences('Revert "feat: add thing (#42)" (#99)\r', "o/r").prNumbers,
    [42],
  );
  assert.deepEqual(parseRevertReferences("feat: normal commit (#42)", "o/r").prNumbers, []);
});

test("parseRevertReferences parses subject, Reverts lists, commit SHAs, and culprit markers", () => {
  const message = [
    'Revert "fix: bug (#10)" (#11)',
    "",
    "- Reverts #12, O/R#13, and other/repo#99",
    "Reverts #14 and #15",
    "Reverts #16foo",
    `This reverts commit ${TARGET}.`,
    `<!-- red-main-revert culprit=${SHA2} -->`,
  ].join("\n");

  assert.deepEqual(parseRevertReferences(message, "o/r"), {
    prNumbers: [10, 12, 13, 14, 15],
    targetShas: [TARGET, SHA2],
  });
});

test("scanCommitForReverts and selectFreshReverts filter already-listed commits and track unread targets", () => {
  const scan1 = scanCommitForReverts(
    {
      sha: SHA1,
      message: `This reverts commit ${TARGET}\n`,
      resolvedTargetPrs: { [TARGET]: 55 },
    },
    "o/r",
  );
  const scan2 = scanCommitForReverts(
    {
      sha: SHA2,
      message: `<!-- red-main-revert culprit=${TARGET} -->`,
      resolvedTargetPrs: { [TARGET]: "unread" },
    },
    "o/r",
  );

  const selected = selectFreshReverts([scan1, scan2], new Set([SHA1]));
  assert.deepEqual(selected, {
    freshCommits: [SHA2],
    revertedPrs: [],
    unreadByCommit: { [SHA2]: [TARGET] },
    alreadyListedCommits: [SHA1],
    unproven: true,
  });

  const allFresh = selectFreshReverts([scan1], new Set());
  assert.deepEqual(allFresh, {
    freshCommits: [SHA1],
    revertedPrs: [55],
    unreadByCommit: {},
    alreadyListedCommits: [],
    unproven: false,
  });
});
