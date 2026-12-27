// test-scope: .github/capabilities/demotion-revert/range-attribution.ts .github/capabilities/demotion-revert/run-gate.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  attributeCommitRange,
  canLookupMergeQueue,
  classifyMergeQueueResult,
  collectMergeQueuePrNumbers,
  evaluateBaseSha,
  extractPrNumberFromSubject,
  MAX_RANGE_COMMITS,
  noRangeMessage,
  selectGreenBaseRun,
} from "./range-attribution.ts";

const BASE = "89abcdef0123456789abcdef0123456789abcdef";
const MID = "fedcba9876543210fedcba9876543210fedcba98";
const HEAD = "0123456789abcdef0123456789abcdef01234567";
const SIDE = "3333333333333333333333333333333333333333";

test("noRangeMessage covers every no_range reason with exact wording", () => {
  assert.match(noRangeMessage("base-read-failed"), /^Main's earlier full runs could not be read,/u);
  assert.match(
    noRangeMessage("no-green-base"),
    /^No green full run on main came before this one,/u,
  );
  assert.equal(
    noRangeMessage("same-commit", { base: HEAD }),
    "Main's last green full run is at this same commit, so no merge is implicated; only the head commit is listed.",
  );
  assert.match(
    noRangeMessage("compare-read-failed", { base: BASE }),
    new RegExp(
      `The commits since main's last green full run at \`${BASE}\` could not be listed`,
      "u",
    ),
  );
  assert.match(
    noRangeMessage("too-many-commits", { base: BASE, totalCommits: 301 }),
    new RegExp(
      `The 301 commits since main's last green full run at \`${BASE}\` are more than the ${MAX_RANGE_COMMITS}`,
      "u",
    ),
  );
  assert.match(
    noRangeMessage("chain-misses-base", { base: BASE }),
    new RegExp(
      `Main's first-parent history from this commit does not reach its last green full run at \`${BASE}\``,
      "u",
    ),
  );
});

test("selectGreenBaseRun picks the newest schedule or workflow_dispatch run on main before runCreated", () => {
  const picked = selectGreenBaseRun(
    [
      {
        head_branch: "main",
        event: "workflow_dispatch",
        created_at: "2026-10-17T12:00:00Z",
        head_sha: SIDE,
      },
      {
        head_branch: "main",
        event: "schedule",
        created_at: "2026-10-17T14:00:00Z",
        head_sha: BASE,
      },
      {
        head_branch: "main",
        event: "pull_request",
        created_at: "2026-10-17T15:00:00Z",
        head_sha: MID,
      },
      {
        head_branch: "feature",
        event: "schedule",
        created_at: "2026-10-17T15:30:00Z",
        head_sha: MID,
      },
      {
        head_branch: "main",
        event: "schedule",
        created_at: "2026-10-17T17:00:00Z",
        head_sha: HEAD,
      },
    ],
    "2026-10-17T16:26:00Z",
  );
  assert.equal(picked, BASE);
  assert.equal(selectGreenBaseRun([], "2026-10-17T16:26:00Z"), null);
});

test("evaluateBaseSha and attributeCommitRange cover all no_range outcomes and first-parent walking", () => {
  const noBase = evaluateBaseSha(null, HEAD);
  assert.equal(noBase?.ok, false);
  if (noBase && !noBase.ok) assert.equal(noBase.reason, "no-green-base");

  const sameCommit = evaluateBaseSha(HEAD, HEAD);
  assert.equal(sameCommit?.ok, false);
  if (sameCommit && !sameCommit.ok) assert.equal(sameCommit.reason, "same-commit");

  const tooMany = attributeCommitRange({
    base: BASE,
    headSha: HEAD,
    totalCommits: 301,
    commits: [],
  });
  assert.equal(tooMany.ok, false);
  if (!tooMany.ok) assert.equal(tooMany.reason, "too-many-commits");

  const missesBase = attributeCommitRange({
    base: BASE,
    headSha: HEAD,
    totalCommits: 1,
    commits: [{ sha: HEAD, parentSha: MID, author: "bob", subject: "fix: disconnected (#2)" }],
  });
  assert.equal(missesBase.ok, false);
  if (!missesBase.ok) assert.equal(missesBase.reason, "chain-misses-base");

  const valid = attributeCommitRange({
    base: BASE,
    headSha: HEAD,
    totalCommits: 3,
    commits: [
      { sha: SIDE, parentSha: BASE, author: "carol", subject: "wip side branch" },
      { sha: MID, parentSha: BASE, author: "alice", subject: "feat: first (#8259)" },
      { sha: HEAD, parentSha: MID, author: "bob", subject: "ci: second (#8260)" },
    ],
  });
  assert.deepEqual(valid, {
    ok: true,
    base: BASE,
    range: [
      { sha: MID, author: "alice", subject: "feat: first (#8259)" },
      { sha: HEAD, author: "bob", subject: "ci: second (#8260)" },
    ],
  });
});

test("merge-queue PR collection and classification distinguish lane, human-only, and unproven runs", () => {
  assert.equal(extractPrNumberFromSubject("feat: hello (#1234)"), 1234);
  assert.equal(extractPrNumberFromSubject("chore: no pr"), null);

  assert.deepEqual(collectMergeQueuePrNumbers({ explicitPrNumbers: [10, 20, 10] }), {
    prNumbers: [10, 20],
    missing: false,
  });
  assert.deepEqual(
    collectMergeQueuePrNumbers({
      range: [
        { sha: MID, author: "alice", subject: "feat: a (#1)" },
        { sha: HEAD, author: "bob", subject: "direct push" },
      ],
    }),
    { prNumbers: [1], missing: true },
  );
  assert.deepEqual(collectMergeQueuePrNumbers({ range: [] }), { prNumbers: [], missing: true });

  assert.equal(canLookupMergeQueue("melodic-automation-lanes[bot]", false), true);
  assert.equal(canLookupMergeQueue("melodic-automation-lanes[bot]", true), false);
  assert.equal(canLookupMergeQueue("", false), false);

  const allHuman = classifyMergeQueueResult({
    configuredIdentity: "melodic-automation-lanes[bot]",
    expectedCount: 2,
    rateLimit: { cost: 1, remaining: 4999 },
    nodes: [
      {
        actor: { __typename: "User", login: "alice" },
        enqueuer: { __typename: "User", login: "alice" },
      },
      {
        actor: { __typename: "User", login: "bob" },
        enqueuer: { __typename: "User", login: "bob" },
      },
    ],
  });
  assert.deepEqual(allHuman, {
    lane: false,
    logLine: "merge-queue lookup for 2 pull requests: cost 1 remaining 4999",
  });

  const mixedLane = classifyMergeQueueResult({
    configuredIdentity: "melodic-automation-lanes[bot]",
    expectedCount: 2,
    rateLimit: { cost: 1, remaining: 4998 },
    nodes: [
      {
        actor: { __typename: "User", login: "alice" },
        enqueuer: { __typename: "User", login: "alice" },
      },
      {
        actor: { __typename: "Bot", login: "melodic-automation-lanes" },
        enqueuer: { __typename: "Bot", login: "melodic-automation-lanes" },
      },
    ],
  });
  assert.equal(mixedLane.lane, true);

  const unproven = classifyMergeQueueResult({
    configuredIdentity: "melodic-automation-lanes[bot]",
    expectedCount: 1,
    rateLimit: { cost: 1, remaining: 4997 },
    nodes: [null],
  });
  assert.equal(unproven.lane, true);

  const failedGql = classifyMergeQueueResult({
    configuredIdentity: "melodic-automation-lanes[bot]",
    expectedCount: 1,
    rateLimit: null,
    nodes: null,
  });
  assert.equal(failedGql.lane, true);
});
