// test-scope: .github/scripts/pr-unblock/fixtures/lane-summary-claude-review-20167.txt
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";

import { FINDING_STANDS, MARKER_AUTHOR_ID, securitySignals, VERIFY_NOTE_MARKER } from "./address-feedback.mjs";
import { FINDING_ANSWERED } from "./adjudicate-feedback.mjs";
import { renderReply } from "./publish-feedback.mjs";
import { clearedRoots, judgeThread, LANE_CLEARED_DEFAULT, laneClearedFrom, resolveThreads } from "./resolve-threads.mjs";

const APP = 900;
const CLAUDE = 41;
const CODEX = 199175422;
const OWNER = 100;
const STRANGER = 555;
const HEAD = "a".repeat(40);

const REVIEW = "This drops the error the caller needs.";
const CRITICAL_REVIEW = "severity: CRITICAL\n\nThis writes the token to the log.";
const laneFooter = (lane) => `\n\n\`claude-lane: ${lane}\``;
const reply = (disposition) => renderReply({ disposition, evidence: ["lib/a.mjs:3"], fixSha: disposition === "VALID" ? HEAD : "", note: "The lane's note." });
const VALID = reply("VALID");
const ANSWERED = `${FINDING_ANSWERED}\n**pr-unblock / adjudicate-feedback: the finding does not hold, resolved**`;

let nextId = 1;
function make(comments, { id = "PRRT_a", outdated = false, resolved = false } = {}) {
  const rows = comments.map(([user, body]) => ({ id: nextId++, user: { id: user }, body, pull_request_review_id: 7 }));
  const thread = {
    id,
    isResolved: resolved,
    isOutdated: outdated,
    comments: {
      totalCount: rows.length,
      nodes: rows.map((row, i) => ({
        databaseId: row.id,
        lastEditedAt: comments[i][2] ? "2026-11-01T00:00:00Z" : null,
        editor: comments[i][2] ? { databaseId: comments[i][2] } : null,
      })),
    },
  };
  return { thread, rows };
}

const NO_SECURITY = { reviewed: new Set(), holds: [] };
const judge = (made, { review = { commit_id: HEAD, submitted_at: "2026-11-01T00:00:00Z" }, security = NO_SECURITY } = {}) =>
  judgeThread({ ...made, review, security, reviewerId: CLAUDE, reviewerIds: [CODEX], appId: APP });

test("a bot finding the lane answered VALID or an adjudication answered resolves, outdated or not", () => {
  assert.equal(judge(make([[CLAUDE, REVIEW], [APP, VALID]])), "answered");
  assert.equal(judge(make([[CLAUDE, REVIEW], [APP, reply("INCORRECT")], [APP, ANSWERED]])), "answered");
  assert.equal(judge(make([[MARKER_AUTHOR_ID, `${REVIEW}${laneFooter("claude-review")}`], [APP, VALID]])), "answered");
});

test("an outdated bot finding resolves; a current one with no answer stays", () => {
  assert.equal(judge(make([[CLAUDE, REVIEW]], { outdated: true })), "outdated");
  assert.equal(judge(make([[CLAUDE, REVIEW]])), "current");
  assert.equal(judge(make([[CLAUDE, REVIEW], [APP, VALID], [CLAUDE, "Still wrong."]])), "current");
  assert.equal(judge(make([[CLAUDE, REVIEW], [APP, VALID], [CLAUDE, "Still wrong."]], { outdated: true })), "outdated");
});

test("a CRITICAL bot finding stays open, answered or outdated", () => {
  assert.equal(judge(make([[CLAUDE, CRITICAL_REVIEW], [APP, VALID]])), "person-decides");
  assert.equal(judge(make([[CLAUDE, CRITICAL_REVIEW]], { outdated: true })), "person-decides");
  assert.equal(judge(make([[MARKER_AUTHOR_ID, `${CRITICAL_REVIEW}${laneFooter("claude-review")}`], [APP, VALID]])), "person-decides");
  assert.equal(judge(make([[CLAUDE, REVIEW], [CLAUDE, CRITICAL_REVIEW]], { outdated: true })), "person-decides");
});

test("a security finding a person decides stays open: unrated security-review, a listed bot's on a held or unreviewed head", () => {
  assert.equal(judge(make([[MARKER_AUTHOR_ID, `Unsafe eval.${laneFooter("claude-security-review")}`], [APP, VALID]])), "person-decides");
  assert.equal(judge(make([[MARKER_AUTHOR_ID, `severity: IMPORTANT\n\nUnsafe eval.${laneFooter("claude-security-review")}`], [APP, VALID]])), "answered");
  const codex = () => make([[CODEX, REVIEW]], { outdated: true });
  assert.equal(judge(codex()), "person-decides", "the security-review lane has not reviewed the bot's head");
  const reviewed = securitySignals([{ user: { id: MARKER_AUTHOR_ID }, body: `<!-- claude-lane-reviewed-head lane=claude-security-review sha=${HEAD} -->` }]);
  assert.equal(judge(codex(), { security: reviewed }), "outdated");
  assert.equal(judge(codex(), { security: { ...reviewed, holds: [{ sha: HEAD, at: 0 }] } }), "person-decides");
});

test("a human-authored or human-joined thread stays open", () => {
  assert.equal(judge(make([[OWNER, REVIEW]], { outdated: true })), "not-bot-only");
  assert.equal(judge(make([[CLAUDE, REVIEW], [APP, VALID], [OWNER, "Thanks"]], { outdated: true })), "not-bot-only");
  assert.equal(judge(make([[CLAUDE, REVIEW], [STRANGER, "+1"], [APP, VALID]])), "not-bot-only");
  assert.equal(judge(make([[CLAUDE, REVIEW, OWNER], [APP, VALID]])), "not-bot-only");
  assert.equal(judge(make([[CLAUDE, REVIEW, CLAUDE], [APP, VALID]])), "answered");
  assert.equal(judge(make([[APP, "note"]], { outdated: true })), "not-bot-only");
});

test("a thread the lane left open or a pr-verify note stays open even when outdated", () => {
  for (const body of [reply("INCORRECT"), reply("UNCERTAIN"), reply("VALID-defer"), `${FINDING_STANDS}\n**the finding stands**`]) {
    assert.equal(judge(make([[CLAUDE, REVIEW], [APP, body]], { outdated: true })), "left-open", body.split("\n")[0]);
  }
  assert.equal(judge(make([[MARKER_AUTHOR_ID, `${VERIFY_NOTE_MARKER}\nA note.`]], { outdated: true })), "verifier-note");
  assert.equal(judge(make([[CLAUDE, REVIEW]], { outdated: true, resolved: true })), "resolved");
});

function fakeApi({ author = { id: OWNER, type: "User" }, made = [], changed = new Set(), edits = {}, failing = new Set(), issueComments = [], heads = [HEAD] } = {}) {
  const calls = [];
  const threads = made.map(({ thread }) => thread);
  const rows = made.flatMap((m) => m.rows);
  return {
    calls,
    getPull: async () => ({ user: author, head: { sha: heads.length > 1 ? heads.shift() : heads[0] } }),
    listThreads: async () => threads,
    listReviewComments: async () => rows,
    listReviews: async () => [{ id: 7, commit_id: HEAD, submitted_at: "2026-11-01T00:00:00Z", user: { id: CLAUDE } }],
    listIssueComments: async () => issueComments,
    readThread: async (id) => {
      const thread = threads.find((t) => t.id === id);
      const nodes = thread.comments.nodes.map((node, i) => {
        const [body, editor] = edits[id]?.[i] ?? [rows.find((row) => row.id === node.databaseId).body];
        return editor ? { ...node, body, lastEditedAt: "2026-11-02T00:00:00Z", editor: { databaseId: editor } } : { ...node, body };
      });
      const ids = nodes.map((node) => node.databaseId);
      const commentIds = changed.has(id) ? [...ids, 99999] : ids;
      return { isResolved: thread.isResolved, isOutdated: thread.isOutdated, pr: 12, commentCount: commentIds.length, commentIds, nodes };
    },
    resolveThread: async (id) => {
      calls.push(id);
      if (failing.has(id)) {
        throw new Error("HTTP 403");
      }
      threads.find((t) => t.id === id).isResolved = true;
      return true;
    },
  };
}

const run = (api) => resolveThreads({ api, pr: 12, appId: APP, reviewerId: CLAUDE, reviewerIds: [CODEX], trustedHumans: new Set([OWNER]) });

test("on an owner PR it resolves only the answered or outdated non-CRITICAL bot threads", async () => {
  const api = fakeApi({
    made: [
      make([[CLAUDE, REVIEW], [APP, VALID]], { id: "PRRT_answered" }),
      make([[CLAUDE, REVIEW]], { id: "PRRT_outdated", outdated: true }),
      make([[CLAUDE, CRITICAL_REVIEW], [APP, VALID]], { id: "PRRT_critical" }),
      make([[OWNER, REVIEW]], { id: "PRRT_human", outdated: true }),
      make([[CLAUDE, REVIEW]], { id: "PRRT_current" }),
    ],
  });
  assert.deepEqual(await run(api), { skipReason: "", resolved: ["PRRT_answered", "PRRT_outdated"] });
  assert.deepEqual(api.calls, ["PRRT_answered", "PRRT_outdated"]);
});

test("a PR the owner did not open is skipped with nothing resolved", async () => {
  for (const author of [{ id: STRANGER, type: "User" }, { id: APP, type: "Bot" }, { id: OWNER, type: "Bot" }]) {
    const api = fakeApi({ author, made: [make([[CLAUDE, REVIEW], [APP, VALID]])] });
    assert.deepEqual(await run(api), { skipReason: "not-applicable", resolved: [] }, JSON.stringify(author));
    assert.deepEqual(api.calls, []);
  }
});

test("a thread that changed since it was read is left open; a failed resolve fails the job after the rest", async () => {
  const changed = fakeApi({ made: [make([[CLAUDE, REVIEW], [APP, VALID]], { id: "PRRT_x" })], changed: new Set(["PRRT_x"]) });
  assert.deepEqual(await run(changed), { skipReason: "", resolved: [] });
  assert.deepEqual(changed.calls, []);
  const failing = fakeApi({
    made: [make([[CLAUDE, REVIEW], [APP, VALID]], { id: "PRRT_f" }), make([[CLAUDE, REVIEW], [APP, VALID]], { id: "PRRT_g" })],
    failing: new Set(["PRRT_f"]),
  });
  await assert.rejects(run(failing), /could not resolve PRRT_f/);
  assert.deepEqual(failing.calls, ["PRRT_f", "PRRT_g"]);
});

test("a comment edited between the reads is judged again: rated CRITICAL or edited by a person, the thread stays open", async () => {
  const made = () => [make([[CLAUDE, REVIEW], [APP, VALID]], { id: "PRRT_e" }), make([[CLAUDE, REVIEW], [APP, VALID]], { id: "PRRT_kept" })];
  for (const edit of [[CRITICAL_REVIEW, CLAUDE], [REVIEW, OWNER]]) {
    const api = fakeApi({ made: made(), edits: { PRRT_e: [edit] } });
    assert.deepEqual(await run(api), { skipReason: "", resolved: ["PRRT_kept"] }, JSON.stringify(edit));
    assert.deepEqual(api.calls, ["PRRT_kept"]);
  }
  const own = fakeApi({ made: made(), edits: { PRRT_e: [["This drops the error, as noted.", CLAUDE]] } });
  assert.deepEqual((await run(own)).resolved, ["PRRT_e", "PRRT_kept"]);
});

const REPO = "o/r.x";
const OLD = "b".repeat(40);
const LOOSENED = `**Critical (blocking): Fail a change that loosens a check.**\n\nThe PR body has no Loosened checks section.${laneFooter("claude-review")}`;
const OWNER_REPLY = "Intended loosening, decided by the owner in session.";
const clearedLine = (id) => `cleared: https://github.com/${REPO}/pull/12#discussion_r${id}`;
const CAPTURED = readFileSync(new URL("./fixtures/lane-summary-claude-review-20167.txt", import.meta.url), "utf8");
const CAPTURED_HEAD = "4c64300892bed7a44cf1937195d89e0455d1cf14";
const summary = ({ lane = "claude-review", sha = HEAD, findings = 0, lines = [], author = MARKER_AUTHOR_ID } = {}) => ({
  user: { id: author },
  body: `${CAPTURED.replaceAll(CAPTURED_HEAD, sha).replaceAll("claude-review", lane).replace("0 finding(s), 0 as inline", `${findings} finding(s), 0 as inline`)}\n${lines.join("\n")}`,
});

test("the captured lane summary is what clearedRoots reads: marker, full read and 0 findings", () => {
  const roots = clearedRoots({ comments: [summary({ sha: CAPTURED_HEAD, lines: [clearedLine(4733684109)] })], head: CAPTURED_HEAD, repository: REPO, pr: 12 });
  assert.deepEqual([...roots], [[4733684109, "claude-review"]]);
  assert.equal(clearedRoots({ comments: [{ user: { id: MARKER_AUTHOR_ID }, body: CAPTURED }], head: CAPTURED_HEAD, repository: "melodic-software/claude-code-plugins", pr: 20167 }).size, 0, "its free-text cleared sentence clears nothing");
});
const loosened = (id = "PRRT_c", extra = [[OWNER, OWNER_REPLY]]) => make([[MARKER_AUTHOR_ID, LOOSENED], ...extra], { id });
const runCleared = (api, laneCleared) => {
  const lines = [];
  return resolveThreads({ api, pr: 12, repository: REPO, appId: APP, reviewerId: CLAUDE, reviewerIds: [CODEX], trustedHumans: new Set([OWNER]), log: (line) => lines.push(line), ...(laneCleared && { laneCleared }) }).then((result) => ({ ...result, lines }));
};

test("a lane's cleared line at the current head resolves its CRITICAL thread, owner reply included, and logs it", async () => {
  const made = loosened();
  const api = fakeApi({ made: [made], issueComments: [summary({ lines: [clearedLine(made.rows[0].id)] })] });
  const result = await runCleared(api);
  assert.deepEqual(result.resolved, ["PRRT_c"]);
  assert.ok(result.lines.includes(`PRRT_c: resolved (cleared: claude-review lists it cleared at ${HEAD})`), result.lines.join("\n"));
  const bullet = loosened("PRRT_b", []);
  assert.deepEqual((await runCleared(fakeApi({ made: [bullet], issueComments: [summary({ lines: [`- ${clearedLine(bullet.rows[0].id)}`] })] }))).resolved, ["PRRT_b"]);
});

test("a thread the lane still lists stays open: the summary at the head reports a finding", async () => {
  const made = loosened();
  const link = clearedLine(made.rows[0].id).slice("cleared: ".length);
  const api = fakeApi({ made: [made], issueComments: [summary({ findings: 1, lines: [`already posted: ${link}`, clearedLine(made.rows[0].id)] })] });
  assert.deepEqual((await runCleared(api)).resolved, []);
  assert.deepEqual(api.calls, []);
});

test("a free-text cleared sentence with no cleared line stays open", async () => {
  const made = loosened();
  const link = clearedLine(made.rows[0].id).slice("cleared: ".length);
  const api = fakeApi({ made: [made], issueComments: [summary({ lines: [`**Earlier blocking finding is now cleared.** The finding ([r${made.rows[0].id}](${link})) no longer applies.`, `The thread is cleared: ${link}`] })] });
  const result = await runCleared(api);
  assert.deepEqual(result.resolved, []);
  assert.ok(result.lines.includes("PRRT_c: left open (not-bot-only)"), result.lines.join("\n"));
});

test("a finding whose reviewer text names a never-clear term stays open though cleared", async () => {
  const reasons = [
    "This writes the token to the log.",
    "`run:` echoes `GITHUB_TOKEN` into the step summary.",
    "It leaks the API secret.",
    "This logs the broker's signing key.",
    "It prints APP_PRIVATE_KEY.",
    "An account takeover follows.",
    "It moves runs to a billing plan.",
    "It raises the cost of every run.",
  ];
  for (const reason of reasons) {
    const made = make([[MARKER_AUTHOR_ID, `**Critical (blocking): ${reason}**${laneFooter("claude-review")}`]], { id: "PRRT_n" });
    const api = fakeApi({ made: [made], issueComments: [summary({ lines: [clearedLine(made.rows[0].id)] })] });
    assert.deepEqual((await runCleared(api)).resolved, [], reason);
  }
});

test("an empty never-clear list lets every reason clear", async () => {
  const made = make([[MARKER_AUTHOR_ID, `**Critical (blocking): This writes the token to the log.**${laneFooter("claude-review")}`]], { id: "PRRT_e" });
  const api = fakeApi({ made: [made], issueComments: [summary({ lines: [clearedLine(made.rows[0].id)] })] });
  assert.deepEqual((await runCleared(api, laneClearedFrom('{"never-clear":[]}'))).resolved, ["PRRT_e"]);
});

test("a stale review stays open: the lane's newest summary names an older head", async () => {
  const made = loosened();
  const api = fakeApi({ made: [made], issueComments: [summary({ sha: OLD, lines: [clearedLine(made.rows[0].id)] })] });
  assert.deepEqual((await runCleared(api)).resolved, []);
  const later = loosened("PRRT_l");
  const older = fakeApi({ made: [later], issueComments: [summary({ lines: [] }), summary({ sha: OLD, lines: [clearedLine(later.rows[0].id)] })] });
  assert.deepEqual((await runCleared(older)).resolved, [], "a newer summary at an older head is still not the head's");
});

test("a cleared line in any comment but the lane's own summary resolves nothing", async () => {
  for (const author of [OWNER, APP, null]) {
    const made = loosened("PRRT_o");
    const line = clearedLine(made.rows[0].id);
    const comment = author === null ? { user: { id: MARKER_AUTHOR_ID }, body: `A note.\n${line}` } : summary({ author, lines: [line] });
    const api = fakeApi({ made: [made], issueComments: [comment] });
    assert.deepEqual((await runCleared(api)).resolved, [], String(author));
  }
});

test("a cleared line from the other lane, a stranger's reply, or a strict config leaves the thread open", async () => {
  const made = loosened();
  assert.deepEqual((await runCleared(fakeApi({ made: [made], issueComments: [summary({ lane: "claude-security-review", lines: [clearedLine(made.rows[0].id)] })] }))).resolved, []);
  const stranger = loosened("PRRT_s", [[STRANGER, "+1"]]);
  assert.deepEqual((await runCleared(fakeApi({ made: [stranger], issueComments: [summary({ lines: [clearedLine(stranger.rows[0].id)] })] }))).resolved, []);
  const strict = loosened("PRRT_x");
  const api = fakeApi({ made: [strict], issueComments: [summary({ lines: [clearedLine(strict.rows[0].id)] })] });
  assert.deepEqual((await runCleared(api, { resolve: false, neverClear: [] })).resolved, []);
});

test("the head moving before the resolve re-reads the summary and leaves the thread open", async () => {
  const made = loosened();
  const api = fakeApi({ made: [made], heads: [HEAD, OLD], issueComments: [summary({ lines: [clearedLine(made.rows[0].id)] })] });
  const result = await runCleared(api);
  assert.deepEqual(result.resolved, []);
  assert.ok(result.lines.includes("PRRT_c: left open; it changed since it was read (not-bot-only)"), result.lines.join("\n"));
});

test("lane-cleared config: absent reads the default, resolve false turns it off, a malformed value throws", () => {
  assert.deepEqual(laneClearedFrom(""), { resolve: true, neverClear: [...LANE_CLEARED_DEFAULT["never-clear"]] });
  assert.equal(laneClearedFrom('{"resolve":false}').resolve, false);
  assert.deepEqual(laneClearedFrom('{"never-clear":["token"]}').neverClear, ["token"]);
  for (const bad of ['{"resolve":"yes"}', '{"never-clear":"token"}', '{"never-clear":["a|b"]}']) {
    assert.throws(() => laneClearedFrom(bad), /malformed/, bad);
  }
});
