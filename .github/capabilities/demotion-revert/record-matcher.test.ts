// test-scope: .github/capabilities/demotion-revert/record-matcher.ts .github/capabilities/demotion-revert/run-gate.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  buildFilerLogins,
  collectListedRevertCommits,
  decideExistingRecordAction,
  filterFilerComments,
  findMatchingRecord,
  matchFixIssue,
  parseIssueRecord,
  recordHasLiftBlock,
  selectFixChecks,
} from "./record-matcher.ts";

const AGAIN_PREFIX = "The post-merge check found this failure again: ";

const SHA = "0123456789abcdef0123456789abcdef01234567";
const REV = "fedcba9876543210fedcba9876543210fedcba98";
const RUN_URL = "https://github.com/o/r/actions/runs/4242";

test("buildFilerLogins includes actions bot and valid app bot identity only", () => {
  assert.deepEqual(buildFilerLogins("melodic-automation-lanes[bot]"), {
    filers: ["github-actions%5Bbot%5D", "melodic-automation-lanes%5Bbot%5D"],
    laneFiler: "melodic-automation-lanes[bot]",
  });
  assert.deepEqual(buildFilerLogins("octocat"), {
    filers: ["github-actions%5Bbot%5D"],
    laneFiler: "",
  });
});

test("parseIssueRecord, collectListedRevertCommits, and findMatchingRecord match records accurately", () => {
  assert.equal(parseIssueRecord({ number: 1, pull_request: { url: "x" }, body: "hi" }), null);

  const rec = parseIssueRecord({
    number: 41,
    state: "closed",
    state_reason: "completed",
    body: `  \r\n<!-- babysit-merge-demotion sha=${SHA} signal=schedule -->\r\n\n- Failing run: ${RUN_URL}/attempts/2\n<!-- lift-content v1 hash=abc -->`,
  });
  assert.ok(rec);
  assert.equal(rec.firstLine, `<!-- babysit-merge-demotion sha=${SHA} signal=schedule -->`);
  assert.equal(rec.failingRun, `${RUN_URL}/attempts/2`);
  assert.equal(rec.hasLiftBlock, true);

  const revertRec = parseIssueRecord({
    number: 50,
    state: "open",
    body: `<!-- babysit-merge-demotion sha=${SHA} signal=revert -->\n\n- Revert commit: \`${REV}\``,
  });
  assert.ok(revertRec);
  assert.deepEqual([...collectListedRevertCommits([rec, revertRec])], [REV]);

  const crlfRevertRec = parseIssueRecord({
    number: 51,
    state: "open",
    body: `<!-- babysit-merge-demotion sha=${SHA} signal=revert -->\r\n\r\n- Revert commit: \`${REV}\`\r\n`,
  });
  assert.ok(crlfRevertRec);
  assert.deepEqual([...collectListedRevertCommits([crlfRevertRec])], [REV]);

  assert.equal(
    findMatchingRecord([rec], { sha: SHA, signal: "schedule", runUrl: RUN_URL })?.number,
    41,
  );
  assert.equal(
    findMatchingRecord([rec], { sha: REV, signal: "schedule", runUrl: RUN_URL })?.number,
    41,
  );
  assert.equal(
    findMatchingRecord([rec], {
      sha: REV,
      signal: "canary",
      runUrl: "https://github.com/o/r/actions/runs/9999",
    }),
    null,
  );
  assert.equal(recordHasLiftBlock([rec], 41), true);
  assert.equal(recordHasLiftBlock([rec], 99), false);
});

test("decideExistingRecordAction covers comments, reopening, dedupe, unrelated pass, and lift comments", () => {
  const openRec = parseIssueRecord({
    number: 41,
    state: "open",
    body: `<!-- babysit-merge-demotion sha=${SHA} signal=schedule -->\n\n- Failing run: ${RUN_URL}/attempts/2`,
  });
  const closedRec = parseIssueRecord({
    number: 41,
    state: "closed",
    body: `<!-- babysit-merge-demotion sha=${SHA} signal=schedule -->\n\n- Failing run: ${RUN_URL}/attempts/2`,
  });
  assert.ok(openRec && closedRec);

  const bodies = filterFilerComments(
    [
      { user: { login: "someone" }, body: `${AGAIN_PREFIX}${RUN_URL}/attempts/3` },
      { user: { login: "github-actions[bot]" }, body: `${AGAIN_PREFIX}${RUN_URL}/attempts/4` },
    ],
    "melodic-automation-lanes[bot]",
  );
  assert.deepEqual(bodies, [`${AGAIN_PREFIX}${RUN_URL}/attempts/4`]);

  assert.equal(
    decideExistingRecordAction({
      record: openRec,
      passed: false,
      runUrl: RUN_URL,
      attempt: 2,
      filerCommentBodies: [],
      canaryBlock: "",
    }).action,
    "no-op-already-recorded",
  );

  assert.equal(
    decideExistingRecordAction({
      record: closedRec,
      passed: false,
      runUrl: RUN_URL,
      attempt: 3,
      filerCommentBodies: bodies,
      canaryBlock: "<!-- lift-content v1 abc -->",
    }).action,
    "reopen-and-comment",
  );

  const passOk = decideExistingRecordAction({
    record: closedRec,
    passed: true,
    runUrl: RUN_URL,
    attempt: 3,
    filerCommentBodies: [],
    canaryBlock: "",
  });
  assert.equal(passOk.action, "comment");
  assert.equal(passOk.note, `re-run passed: ${RUN_URL}/attempts/3`);

  const unrelatedPass = decideExistingRecordAction({
    record: openRec,
    passed: true,
    runUrl: "https://github.com/o/r/actions/runs/9999",
    attempt: 2,
    filerCommentBodies: [],
    canaryBlock: "",
  });
  assert.equal(unrelatedPass.action, "no-op-unrelated-pass");
});

test("selectFixChecks and matchFixIssue enforce valid check names, cap at 5, and match legacy slugs", () => {
  assert.deepEqual(selectFixChecks(["Test Bash"]), {
    newlyNamed: ["Test Bash"],
    fixChecks: ["Test Bash"],
    fixOver: false,
  });
  assert.deepEqual(
    selectFixChecks(["bad babysit-merge-demotion", "bad post-merge-failure", "bad$name"]),
    { newlyNamed: [], fixChecks: [], fixOver: true },
  );

  const selected = selectFixChecks([
    "suite-1: detail A",
    "suite-1: detail B",
    "suite-2",
    "suite-3",
    "suite-4",
    "suite-5",
    "suite-6",
    "bad$check",
  ]);
  assert.deepEqual(selected, {
    newlyNamed: ["suite-1", "suite-2", "suite-3", "suite-4", "suite-5", "suite-6"],
    fixChecks: ["suite-1", "suite-2", "suite-3", "suite-4", "suite-5"],
    fixOver: true,
  });

  const legacyClosed = parseIssueRecord({
    number: 12,
    state: "closed",
    state_reason: "completed",
    body: "<!-- post-merge-fix check=test-bash (linux) -->\n\nbody",
  });
  const muted = parseIssueRecord({
    number: 13,
    state: "closed",
    state_reason: "not_planned",
    body: "<!-- post-merge-fix check=Lint Repo -->\n\nbody",
  });
  assert.ok(legacyClosed && muted);

  assert.equal(matchFixIssue([legacyClosed], "Test Bash (linux)").action, "reopen");
  assert.equal(matchFixIssue([muted], "Lint Repo").action, "muted");
  assert.equal(matchFixIssue([], "Test Node").action, "file-new");
});
