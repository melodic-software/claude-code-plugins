// test-scope: .github/capabilities/demotion-revert/record-renderer.ts .github/capabilities/demotion-revert/range-attribution.ts .github/capabilities/demotion-revert/record-matcher.ts .github/capabilities/demotion-revert/run-gate.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  recordMarker,
  renderCanaryLiftComment,
  renderDemotionRecord,
  renderFixIssue,
  renderRevertRecord,
  renderUndeliveredNote,
} from "./record-renderer.ts";

const SHA = "0123456789abcdef0123456789abcdef01234567";
const BASE = "89abcdef0123456789abcdef0123456789abcdef";
const MID = "fedcba9876543210fedcba9876543210fedcba98";
const REPO_URL = "https://github.com/o/r";
const SIGHTING = "https://github.com/o/r/actions/runs/4242/attempts/2";

test("renderDemotionRecord renders schedule and dispatch signals for single, range, and no_range cases", () => {
  const scheduleRange = renderDemotionRecord({
    signal: "schedule",
    lane: true,
    runSha: SHA,
    repoUrl: REPO_URL,
    sighting: SIGHTING,
    commitMessage: "ci: record suite times (#8260)",
    base: BASE,
    range: [
      { sha: MID, author: "alice", subject: "feat: join (#8259)" },
      { sha: SHA, author: "bob", subject: "ci: record suite times (#8260)" },
    ],
    newlyNamed: ["Test Bash", "Lint Repo"],
  });
  assert.equal(scheduleRange.marker, recordMarker("babysit-merge-demotion", SHA, "schedule"));
  assert.equal(scheduleRange.title, "Post-merge schedule failure after #8259..#8260");
  assert.match(
    scheduleRange.body,
    /^<!-- babysit-merge-demotion sha=0123456789abcdef0123456789abcdef01234567 signal=schedule -->\n/u,
  );
  assert.match(scheduleRange.body, /attributed to the range of 2 commits/u);
  assert.match(
    scheduleRange.body,
    /- Main at the failing run: `0123456789abcdef0123456789abcdef01234567`/u,
  );
  assert.match(scheduleRange.body, /- Newly failing: Test Bash, Lint Repo/u);

  const dispatchHumanOnly = renderDemotionRecord({
    signal: "dispatch",
    lane: false,
    runSha: SHA,
    repoUrl: REPO_URL,
    sighting: SIGHTING,
    commitMessage: "fix: human merge (#1234)",
    base: BASE,
    range: [{ sha: SHA, author: "octocat", subject: "fix: human merge (#1234)" }],
  });
  assert.equal(dispatchHumanOnly.marker, recordMarker("post-merge-failure", SHA, "dispatch"));
  assert.equal(dispatchHumanOnly.title, "Post-merge dispatch failure after #1234");
  assert.match(
    dispatchHumanOnly.body,
    /No merge in it was put in the merge queue by the lanes App; the fix issues fix main\./u,
  );
  assert.match(
    dispatchHumanOnly.body,
    /- Pull request: https:\/\/github\.com\/o\/r\/pull\/1234, by octocat/u,
  );

  const noRangeRec = renderDemotionRecord({
    signal: "schedule",
    lane: true,
    runSha: SHA,
    repoUrl: REPO_URL,
    sighting: SIGHTING,
    commitMessage: "chore: no pr",
    noRange:
      "No green full run on main came before this one, so the merges this failure covers are unknown; only the head commit is listed.",
    fixOver: true,
  });
  assert.equal(noRangeRec.title, `Post-merge schedule failure at ${SHA.slice(0, 12)}`);
  assert.match(noRangeRec.body, /No green full run on main came before this one/u);
  assert.match(noRangeRec.body, /More checks failed than were filed as fix issues/u);
});

test("renderDemotionRecord renders canary signal with removers, lift block, and multi-commit fallback", () => {
  const withRemovers = renderDemotionRecord({
    signal: "canary",
    lane: true,
    runSha: SHA,
    repoUrl: REPO_URL,
    sighting: SIGHTING,
    commitMessage: "fix: head (#1234)",
    removers: [
      { sha: MID, prNumber: 500 },
      { sha: SHA, prNumber: null },
    ],
    canaryBlock: "<!-- lift-content v1 abc -->",
  });
  assert.equal(withRemovers.title, `Post-merge canary failure after #500, ${SHA.slice(0, 12)}`);
  assert.match(
    withRemovers.body,
    /- Pull request: https:\/\/github\.com\/o\/r\/pull\/500 \(commit `fedcba9876543210fedcba9876543210fedcba98`\), direct push `0123456789abcdef0123456789abcdef01234567`/u,
  );
  assert.match(withRemovers.body, /- Merge commit: `0123456789abcdef0123456789abcdef01234567`/u);
  assert.match(withRemovers.body, /<!-- lift-content v1 abc -->$/u);

  const partialPush = renderDemotionRecord({
    signal: "canary",
    lane: true,
    runSha: SHA,
    repoUrl: REPO_URL,
    sighting: SIGHTING,
    commitMessage: "fix: head (#1234)",
    pushedCount: 3,
    wholePush: false,
  });
  assert.equal(partialPush.title, `Post-merge canary failure at ${SHA.slice(0, 12)}`);
  assert.match(partialPush.body, /the push's commits were not all read/u);
  assert.match(partialPush.body, /Only a person's direct close/u);
});

test("renderRevertRecord renders revert signal title, body, unread targets, and lift block", () => {
  const rendered = renderRevertRecord({
    runSha: SHA,
    repoUrl: REPO_URL,
    sighting: SIGHTING,
    revertedPrs: [42, 43],
    freshCommits: [MID],
    unreadByCommit: { [MID]: [BASE] },
    revertBlock: "<!-- lift-content v1 rev -->",
  });
  assert.equal(rendered.marker, recordMarker("babysit-merge-demotion", SHA, "revert"));
  assert.equal(rendered.title, `Re-land or confirm the revert of #42, #43 at ${SHA.slice(0, 12)}`);
  assert.match(
    rendered.body,
    /^<!-- babysit-merge-demotion sha=0123456789abcdef0123456789abcdef01234567 signal=revert -->\n/u,
  );
  assert.match(rendered.body, /- Reverted pull request: https:\/\/github\.com\/o\/r\/pull\/42/u);
  assert.match(
    rendered.body,
    /- Reverted pull request could not be read: commit `89abcdef0123456789abcdef0123456789abcdef`/u,
  );
  assert.match(rendered.body, /- Revert commit: `fedcba9876543210fedcba9876543210fedcba98`/u);
  assert.match(rendered.body, /<!-- lift-content v1 rev -->$/u);
});

test("renderFixIssue, renderCanaryLiftComment, and renderUndeliveredNote format expected markdown", () => {
  const fix = renderFixIssue({
    check: "Test Bash",
    sha: SHA,
    signal: "schedule",
    onRecord: "demotion record #900",
    merges: "`89abcdef0123..0123456789ab`, listed on demotion record #900",
    runLink: SIGHTING,
  });
  assert.equal(fix.title, `Fix Test Bash on main, failing since ${SHA.slice(0, 12)}`);
  assert.match(fix.body, /^<!-- post-merge-fix check=Test Bash -->\n/u);
  assert.match(
    renderCanaryLiftComment("<!-- lift-content v1 x -->"),
    /babysit_merge_policy\.py `_lift`/u,
  );
  assert.match(renderUndeliveredNote(["#1 failed"]), /^- #1 failed$/mu);
});
