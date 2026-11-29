import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { WITHHELD_SUMMARY } from "../pr-verify/write-verdict.mjs";
import { keepThreads, staleVerifyNotes, threadAuthors, VERIFY_NOTE_MARKER } from "./address-feedback.mjs";
import { CREDENTIAL_HOLD } from "./gate-source.mjs";
import { failComment, main, noteComments, notePath, postNotes, readVerdict } from "./verify-notes.mjs";
import { pythonVerify, ReaderRateLimited } from "../pr-merge/verifier.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";

const APP = 337595936;
const ACTIONS_BOT = 41898282;
const HEAD = "a".repeat(40);
const OLD_HEAD = "c".repeat(40);
const NAME = `pr-verify-42-${HEAD}-fail`;
const FILES = ["plugins/x/a.py", "plugins/x/b.md"];
const verdictText = (extra = {}) =>
  JSON.stringify({ verdict: "fail", pr: 42, head_sha: HEAD, summary: "Spec item 2 is unmet.", notes: ["`plugins/x/a.py:12` returns early.", "No test covers it."], ...extra });

function fakeApi({ pull = {}, reviewComments = [], threads = [], issueComments = [], labels = [], queued = false } = {}) {
  const created = [];
  const writes = [];
  return {
    created,
    writes,
    getPull: async () => ({ state: "open", head: { sha: HEAD }, user: { id: APP }, ...pull }),
    listReviewComments: async () => reviewComments,
    listThreads: async () => threads,
    listPullFiles: async () => FILES.map((filename) => ({ filename })),
    createReviewComment: async (pr, fields) => created.push({ pr, ...fields }),
    listIssueComments: async () => issueComments,
    createIssueComment: async (pr, body) => writes.push({ op: "comment", pr, body }),
    updateIssueComment: async (id, body) => writes.push({ op: "update", id, body }),
    listLabels: async () => labels.map((name) => ({ name })),
    addLabels: async (pr, names) => writes.push({ op: "label", pr, names }),
    removeLabel: async (pr, name) => writes.push({ op: "unlabel", pr, name }),
    readQueueEntry: async () => ({ id: "PR_node42", queued }),
    dequeuePull: async (id) => writes.push({ op: "dequeue", id }),
  };
}

test("a note's leading path, with backticks, quotes or a :line, names a changed file", () => {
  assert.equal(notePath("`plugins/x/a.py:12` returns early", FILES), "plugins/x/a.py");
  assert.equal(notePath("plugins/x/b.md: wording", FILES), "plugins/x/b.md");
  assert.equal(notePath("plugins/x/a.py:3-9, the loop", FILES), "plugins/x/a.py");
  assert.equal(notePath("plugins/y/c.py is untested", FILES), null);
  assert.equal(notePath("No test covers it.", FILES), null);
});

test("notes go on their files, and the summary and loose notes on the first named file", () => {
  const comments = noteComments({
    head: HEAD,
    summary: "Spec item 2 is unmet.",
    notes: ["plugins/x/b.md: wording", "No test covers it.", "`plugins/x/a.py:12` returns early."],
    files: FILES,
  });
  assert.deepEqual(
    comments.map((c) => c.path),
    ["plugins/x/a.py", "plugins/x/b.md"],
  );
  for (const { body } of comments) {
    assert.equal(body.split("\n")[0], VERIFY_NOTE_MARKER);
  }
  assert.match(comments[0].body, /```text\nSummary: Spec item 2 is unmet\.\n- No test covers it\.\n- `plugins\/x\/a\.py:12` returns early\.\n```$/);
  assert.match(comments[1].body, /```text\n- plugins\/x\/b\.md: wording\n```$/);
});

test("with no note naming a changed file, everything goes on the first changed file", () => {
  const comments = noteComments({ head: HEAD, summary: "s", notes: ["n"], files: FILES });
  assert.deepEqual(
    comments.map((c) => c.path),
    ["plugins/x/a.py"],
  );
  assert.deepEqual(noteComments({ head: HEAD, summary: "s", notes: [], files: [] }), []);
});

test("model text stays inside its fence", () => {
  const [{ body }] = noteComments({ head: HEAD, summary: "a```b\u001b", notes: [], files: FILES });
  assert.match(body, /```text\nSummary: a'''b\?\n```$/);
});

const words = (n) => Array(n).fill("word").join(" ");
const quoted = (body) => body.slice(body.indexOf("```text\n") + 8, body.lastIndexOf("\n```"));

test("a long note wraps at spaces within 100 columns", () => {
  const body = failComment({ head: HEAD, summary: "s", notes: [words(200)] });
  assert.equal(quoted(body), ["Summary: s", `- ${words(19)}`, ...Array(9).fill(`  ${words(19)}`), `  ${words(10)}`].join("\n"));
});

test("a word longer than the width stays whole on its own line", () => {
  const url = `https://example.com/${"a".repeat(150)}`;
  const body = failComment({ head: HEAD, summary: "s", notes: [`see ${url} end`] });
  assert.equal(quoted(body), ["Summary: s", "- see", `  ${url}`, "  end"].join("\n"));
});

test("a quote over 20 lines folds into a details block, and 20 lines do not", () => {
  const fold = failComment({ head: HEAD, summary: "s", notes: Array(20).fill("n") });
  assert.ok(fold.includes(["<details><summary>What it wrote (21 lines)</summary>", "", "```text", "Summary: s", "- n"].join("\n")));
  assert.ok(fold.includes(["- n", "```", "", "</details>", ""].join("\n")));
  const flat = failComment({ head: HEAD, summary: "s", notes: Array(19).fill("n") });
  assert.ok(!flat.includes("<details>"));
  assert.ok(flat.includes(["", "```text", "Summary: s", "- n"].join("\n")));
});

test("the verdict must be the fail its artifact name names", () => {
  assert.deepEqual(readVerdict(NAME, verdictText()), {
    pr: 42,
    head: HEAD,
    verdict: "fail",
    summary: "Spec item 2 is unmet.",
    notes: ["`plugins/x/a.py:12` returns early.", "No test covers it."],
    withheld: false,
  });
  for (const [name, text] of [
    [`pr-verify-42-${HEAD}-pass`, verdictText()],
    [NAME, verdictText({ verdict: "pass-notes" })],
    [NAME, verdictText({ pr: 43 })],
    [NAME, verdictText({ head_sha: "b".repeat(40) })],
    [NAME, verdictText({ notes: [1] })],
    [`${NAME}-79b4cc554b80dca6`, verdictText({ head_ref: "feat/other" })],
    [`${NAME}-79b4cc554b80dca6`, verdictText()],
  ]) {
    assert.throws(() => readVerdict(name, text), name);
  }
  assert.equal(readVerdict(`${NAME}-79b4cc554b80dca6`, verdictText({ head_ref: "feat/x" })).pr, 42);
  assert.equal(readVerdict(`${NAME}-a27da2afd9962004`, verdictText({ head_ref: "feat/a+b" })).pr, 42);
  assert.equal(readVerdict(`${NAME}-8c8a071ad0e51f5e`, verdictText({ head_ref: "fix/\u00e9" })).pr, 42);
});

test("a name that carries issue numbers must carry the ones the verdict records", () => {
  const issues = (...numbers) => numbers.map((number) => ({ number }));
  const digest = "79b4cc554b80dca6";
  assert.equal(readVerdict(`${NAME}-i7`, verdictText({ linked_issues: issues(7) })).pr, 42);
  assert.equal(readVerdict(`${NAME}-i7.12`, verdictText({ linked_issues: issues(12, 7) })).pr, 42);
  assert.equal(readVerdict(`${NAME}-${digest}-i7`, verdictText({ head_ref: "feat/x", linked_issues: issues(7) })).pr, 42);
  for (const [name, recorded] of [
    [`${NAME}-i7`, issues(8)],
    [`${NAME}-i7`, issues(7, 8)],
    [`${NAME}-i7.8`, issues(7)],
    [`${NAME}-i12.7`, issues(7, 12)],
    [`${NAME}-i7.7`, issues(7)],
    [`${NAME}-i7`, issues()],
    [`${NAME}-i7`, undefined],
    [`${NAME}-i07`, issues(7)],
    [`${NAME}-i`, issues()],
    [`${NAME}-i7.`, issues(7)],
    [`${NAME}-i${Array(11).fill(7).join(".")}`, issues(7)],
    [`${NAME}-i7-${digest}`, issues(7)],
  ]) {
    assert.throws(() => readVerdict(name, verdictText({ head_ref: "feat/x", linked_issues: recorded })), name);
  }
});

const WITHHELD = { pr: 42, head: HEAD, verdict: "fail", summary: WITHHELD_SUMMARY, notes: [], withheld: true };
const credentialComment = (body = `${CREDENTIAL_HOLD}\n\npr-verify withheld its fail at head \`${HEAD}\`: see above.`, id = ACTIONS_BOT) => ({ id: 1, user: { id }, body });
const ops = (api) => api.writes.map(({ op }) => op);

test("readVerdict carries the recorded withheld flag, and only that", () => {
  assert.equal(readVerdict(NAME, verdictText({ withheld: true })).withheld, true);
  assert.equal(readVerdict(NAME, verdictText({ summary: WITHHELD_SUMMARY })).withheld, false);
  for (const withheld of [false, "true", 1, null]) {
    assert.throws(() => readVerdict(NAME, verdictText({ withheld })), /does not record/, String(withheld));
  }
});

test("a withheld fail holds for a person with a security reason, even after the head moved", async () => {
  const verdict = { ...WITHHELD, summary: `Chunk 1 of 2, fail: ${WITHHELD_SUMMARY}` };
  for (const pull of [{}, { user: { id: 7 } }, { head: { sha: OLD_HEAD } }]) {
    const api = fakeApi({ pull });
    await postNotes({ api, verdict, appId: APP, humanGatedLabel: () => "held-for-person", log: () => {} });
    const [label, comment] = api.writes;
    assert.deepEqual(label, { op: "label", pr: 42, names: ["held-for-person"] });
    assert.equal(comment.op, "comment");
    assert.equal(comment.body.split("\n")[0], CREDENTIAL_HOLD);
    assert.match(comment.body, /^<!-- stop-reason lane=pr-verify reason=security -->\nReason: `security`\n/);
    assert.match(comment.body, /rotate any that is real/);
    assert.ok(comment.body.includes(`head \`${HEAD}\``));
  }
});

test("a fail that only quotes the withheld sentence gets no hold", async () => {
  const api = fakeApi();
  await postNotes({ api, verdict: { ...WITHHELD, withheld: false }, appId: APP, log: () => {} });
  assert.deepEqual(api.writes, []);
});

test("the security comment posts once per head, under a label already on for another reason", async () => {
  const run = async (fake) => {
    const api = fakeApi({ labels: ["needs-human"], ...fake });
    await postNotes({ api, verdict: WITHHELD, appId: APP, log: () => {} });
    return ops(api);
  };
  assert.deepEqual(await run({}), ["comment"]);
  assert.deepEqual(await run({ issueComments: [credentialComment()] }), [], "a re-run posts nothing twice");
  assert.deepEqual(await run({ labels: [], issueComments: [credentialComment()] }), ["label"], "a re-run resends the label alone");
  assert.deepEqual(await run({ issueComments: [credentialComment(`${CREDENTIAL_HOLD}\n\npr-verify withheld its fail at head \`${OLD_HEAD}\`: see above.`)] }), ["comment"], "another head's comment");
  assert.deepEqual(await run({ issueComments: [credentialComment(undefined, PERSON)] }), ["comment"], "a person's copy");
  assert.deepEqual(await run({ issueComments: [credentialComment(`A quote.\n${CREDENTIAL_HOLD} \`${HEAD}\``)] }), ["comment"], "the marker off the first line");
});

test("a hold leaves the merge queue at any head, after the label", async () => {
  const api = fakeApi({ pull: { head: { sha: OLD_HEAD } }, queued: true });
  await postNotes({ api, verdict: WITHHELD, appId: APP, log: () => {} });
  assert.deepEqual(ops(api), ["label", "comment", "dequeue"]);
});

test("a closed or merged pull request gets the label and the comment, and no queue step", async () => {
  for (const pull of [{ state: "closed" }, { state: "closed", merged: true }]) {
    const api = { ...fakeApi({ pull, queued: true }), readQueueEntry: async () => assert.fail("a closed pull request has no queue entry") };
    assert.equal(await postNotes({ api, verdict: WITHHELD, appId: APP, humanGatedLabel: () => "held-for-person", log: () => {} }), false);
    assert.deepEqual(ops(api), ["label", "comment"]);
    assert.deepEqual(api.writes[0].names, ["held-for-person"]);
  }
});

test("a failed hold step leaves the other steps, the fail comment and the notes done, then fails", async () => {
  const refused = (api, method) => ({
    ...api,
    [method]: async () => {
      throw new Error(`${method} refused`);
    },
  });
  for (const [method, left] of [
    ["addLabels", ["comment", "dequeue"]],
    ["createIssueComment", ["label", "dequeue"]],
    ["dequeuePull", ["label", "comment"]],
  ]) {
    const api = fakeApi({ queued: true });
    await assert.rejects(postNotes({ api: refused(api, method), verdict: WITHHELD, appId: APP, log: () => {} }), new RegExp(`${method} refused`));
    assert.deepEqual(ops(api), left, method);
    assert.equal(api.created.length, 1, `${method} leaves the notes`);
  }
  const person = fakeApi({ pull: { user: { id: 7 } } });
  await assert.rejects(postNotes({ api: person, verdict: WITHHELD, appId: APP, humanGatedLabel: () => assert.fail("the config is unreadable"), log: () => {} }));
  assert.deepEqual(ops(person), ["comment", "comment", "label"]);
  assert.deepEqual(person.writes[2].names, ["pr-verify-failed"]);
  const lines = [];
  const both = refused(refused(fakeApi(), "addLabels"), "createReviewComment");
  await assert.rejects(postNotes({ api: both, verdict: WITHHELD, appId: APP, log: (line) => lines.push(line) }), /addLabels refused/);
  assert.ok(lines.includes("::error::createReviewComment refused"), lines.join("\n"));
});

test("the notes are posted as file comments on the judged head, once", async () => {
  const api = fakeApi();
  const verdict = readVerdict(NAME, verdictText());
  assert.equal(await postNotes({ api, verdict, appId: APP, log: () => {} }), true);
  assert.deepEqual(
    api.created.map(({ pr, path, commit_id, subject_type }) => ({ pr, path, commit_id, subject_type })),
    [{ pr: 42, path: "plugins/x/a.py", commit_id: HEAD, subject_type: "file" }],
  );
  const again = fakeApi({ reviewComments: [{ user: { id: ACTIONS_BOT }, commit_id: HEAD, original_commit_id: HEAD, path: api.created[0].path, body: api.created[0].body }] });
  assert.equal(await postNotes({ api: again, verdict, appId: APP, log: () => {} }), true);
  assert.deepEqual(again.created, []);
});

test("a note carried forward from an earlier head does not block the new head's note", async () => {
  const verdict = readVerdict(NAME, verdictText());
  const first = fakeApi();
  await postNotes({ api: first, verdict, appId: APP, log: () => {} });
  const earlier = "c".repeat(40);
  const api = fakeApi({ reviewComments: [{ user: { id: ACTIONS_BOT }, commit_id: HEAD, original_commit_id: earlier, path: first.created[0].path, body: first.created[0].body }] });
  assert.equal(await postNotes({ api, verdict, appId: APP, log: () => {} }), true);
  assert.deepEqual(
    api.created.map((c) => c.path),
    ["plugins/x/a.py"],
  );
});

test("a retry after a partial post posts only the comments still missing", async () => {
  const verdict = readVerdict(NAME, verdictText({ notes: ["plugins/x/a.py: one", "plugins/x/b.md: two"] }));
  const full = fakeApi();
  await postNotes({ api: full, verdict, appId: APP, log: () => {} });
  assert.deepEqual(
    full.created.map((c) => c.path),
    FILES,
  );
  const [first] = full.created;
  const retry = fakeApi({ reviewComments: [{ user: { id: ACTIONS_BOT }, commit_id: HEAD, original_commit_id: HEAD, path: first.path, body: first.body }] });
  assert.equal(await postNotes({ api: retry, verdict, appId: APP, log: () => {} }), true);
  assert.deepEqual(
    retry.created.map((c) => c.path),
    ["plugins/x/b.md"],
  );
});

test("a later fail at the head posts again on a path whose note there sits in a resolved thread", async () => {
  const verdict = readVerdict(NAME, verdictText({ notes: ["plugins/x/a.py: one", "plugins/x/b.md: two"] }));
  const first = fakeApi();
  await postNotes({ api: first, verdict, appId: APP, log: () => {} });
  const comments = first.created.map((c, i) => ({ id: 100 + i, user: { id: ACTIONS_BOT }, commit_id: HEAD, original_commit_id: HEAD, path: c.path, body: c.body }));
  const thread = (id, commentId, isResolved) => ({ id, isResolved, comments: { totalCount: 1, nodes: [{ databaseId: commentId }] } });
  const again = fakeApi({ reviewComments: comments, threads: [thread("PRRT_a", 100, true), thread("PRRT_b", 101, false)] });
  assert.equal(await postNotes({ api: again, verdict, appId: APP, log: () => {} }), true);
  assert.deepEqual(
    again.created.map((c) => c.path),
    ["plugins/x/a.py"],
  );
});

test("a posted note opens a thread address-feedback keeps", async () => {
  const api = fakeApi();
  await postNotes({ api, verdict: readVerdict(NAME, verdictText()), appId: APP, log: () => {} });
  const row = { id: 100, user: { id: ACTIONS_BOT }, pull_request_review_id: 10, path: api.created[0].path, line: null, body: api.created[0].body };
  assert.deepEqual(threadAuthors([{ authorId: ACTIONS_BOT, body: row.body }], { reviewerId: 209825114, appId: APP }), [{ author: "verifier" }]);
  const kept = keepThreads({
    threads: [{ id: "PRRT_1", isResolved: false, comments: { totalCount: 1, nodes: [{ databaseId: 100 }] } }],
    reviewComments: [row],
    reviews: [{ id: 10, user: { id: ACTIONS_BOT }, commit_id: HEAD }],
    heads: new Set([HEAD]),
    reviewerId: 209825114,
    appId: APP,
  });
  assert.equal(kept.length, 1);
});

test("nothing is posted on a moved head or a closed PR", async () => {
  const verdict = readVerdict(NAME, verdictText());
  for (const pull of [{ head: { sha: "b".repeat(40) } }, { state: "closed" }]) {
    const api = fakeApi({ pull });
    assert.equal(await postNotes({ api, verdict, appId: APP, log: () => {} }), false);
    assert.deepEqual(api.created, []);
  }
});

test("a lanes App PR's fail opens review threads, adds no label and posts no PR comment", async () => {
  const api = fakeApi();
  assert.equal(await postNotes({ api, verdict: readVerdict(NAME, verdictText()), appId: APP, log: () => {} }), true);
  assert.equal(api.created.length, 1);
  assert.deepEqual(api.writes, []);
});

const PERSON = 153232337;
const personBody = (head) =>
  [
    VERIFY_NOTE_MARKER,
    `The pr-verify verifier failed head \`${head}\`. What it wrote, as data:`,
    "",
    "```text",
    "Summary: Spec item 2 is unmet.",
    "- `plugins/x/a.py:12` returns early.",
    "- No test covers it.",
    "```",
    "",
    "This pull request leaves the merge queue, and ci-status holds it out while it carries `pr-verify-failed`. A pr-verify pass removes the label, at a new commit or at this same head: once a trusted person edits the body, and only trusted people have edited it since the fail, this head is judged again, so a fail on the body or the issues it links needs only the body fixed, no new commit.",
  ].join("\n");

test("a fail on a PR a person opened posts one PR comment and the pr-verify-failed label, and no review thread", async () => {
  const api = fakeApi({ pull: { user: { id: PERSON } } });
  assert.equal(await postNotes({ api, verdict: readVerdict(NAME, verdictText()), appId: APP, log: () => {} }), false);
  assert.deepEqual(api.created, []);
  assert.deepEqual(api.writes, [
    { op: "comment", pr: 42, body: personBody(HEAD) },
    { op: "label", pr: 42, names: ["pr-verify-failed"] },
  ]);
  for (const pull of [{ head: { sha: OLD_HEAD } }, { state: "closed" }]) {
    const moved = fakeApi({ pull: { user: { id: PERSON }, ...pull } });
    assert.equal(await postNotes({ api: moved, verdict: readVerdict(NAME, verdictText()), appId: APP, log: () => {} }), false);
    assert.deepEqual(moved.writes, [], "a moved head or a closed PR changes nothing");
  }
});

test("a fail on a person's PR writes the comment and the label and leaves the merge queue to pr-merge's FAIL wake", async () => {
  const verdict = readVerdict(NAME, verdictText());
  const api = { ...fakeApi({ pull: { user: { id: PERSON } }, queued: true }), readQueueEntry: async () => assert.fail("pr-merge's FAIL wake dequeues a person's PR") };
  await postNotes({ api, verdict, appId: APP, log: () => {} });
  assert.deepEqual(ops(api), ["comment", "label"]);
});

test("a later fail on a person's PR updates its fail comment in place, and a re-run changes nothing", async () => {
  const verdict = readVerdict(NAME, verdictText());
  const old = { id: 9, user: { id: ACTIONS_BOT }, body: personBody(OLD_HEAD) };
  const strangers = [
    { id: 7, user: { id: PERSON }, body: personBody(OLD_HEAD) },
    { id: 8, user: { id: ACTIONS_BOT }, body: "A plain comment." },
  ];
  const later = fakeApi({ pull: { user: { id: PERSON } }, issueComments: [...strangers, old], labels: ["pr-verify-failed"] });
  await postNotes({ api: later, verdict, appId: APP, log: () => {} });
  assert.deepEqual(later.writes, [{ op: "update", id: 9, body: personBody(HEAD) }]);
  const rerun = fakeApi({ pull: { user: { id: PERSON } }, issueComments: [{ ...old, body: personBody(HEAD) }], labels: ["pr-verify-failed"] });
  await postNotes({ api: rerun, verdict, appId: APP, log: () => {} });
  assert.deepEqual(rerun.writes, []);
});

test("verify-notes refuses to run without the lanes App's id, rather than treat every PR as a person's", async () => {
  await assert.rejects(postNotes({ api: fakeApi(), verdict: readVerdict(NAME, verdictText()), log: () => {} }), /lanes App/);
  await assert.rejects(postNotes({ api: fakeApi(), verdict: readVerdict(NAME, verdictText()), appId: 0, log: () => {} }), /lanes App/);
});

test("main names the PR and head only once the notes are on the PR", async () => {
  const dir = tempDir("verify-notes-");
  const env = {
    GITHUB_TOKEN: "t",
    GITHUB_REPOSITORY: "o/r",
    GITHUB_OUTPUT: join(dir, "out"),
    ARTIFACT_NAME: NAME,
    VERDICT_FILE: join(dir, "verdict.json"),
    APP_SENDER_ID: String(APP),
  };
  writeFileSync(env.VERDICT_FILE, verdictText());
  writeFileSync(env.GITHUB_OUTPUT, "");
  await main(env, { api: fakeApi(), log: () => {} });
  assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), `pr-number=42\nhead-sha=${HEAD}\n`);
  writeFileSync(env.GITHUB_OUTPUT, "");
  await main(env, { api: fakeApi({ pull: { state: "closed" } }), log: () => {} });
  assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), "");
  await main(env, { api: fakeApi({ pull: { user: { id: PERSON } } }), log: () => {} });
  assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), "");
  const broken = join(dir, "tracker.json");
  writeFileSync(broken, "{");
  const malformed = { ...env, TRACKER_CONFIG: broken };
  await main(malformed, { api: fakeApi(), log: () => {} });
  assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), `pr-number=42\nhead-sha=${HEAD}\n`);
  writeFileSync(env.VERDICT_FILE, verdictText({ withheld: true }));
  const api = fakeApi();
  await assert.rejects(main(malformed, { api, log: () => {} }), /cannot read/);
  assert.deepEqual(ops(api), ["comment"]);
  assert.equal(api.created.length, 1, "the notes still post");
});

const OLD = "b".repeat(40);
const noteBody = (head) => noteComments({ head, summary: "s", notes: [], files: FILES })[0].body;
const thread = (id, { resolved = false, author = ACTIONS_BOT, body = noteBody(OLD), commit = OLD } = {}) => ({
  id,
  isResolved: resolved,
  isOutdated: true,
  comments: { totalCount: 1, nodes: [{ databaseId: 1 }] },
  root: { nodes: [{ author: { databaseId: author }, body, originalCommit: commit ? { oid: commit } : null }] },
});
const PASS = `pr-verify-42-${HEAD}-pass`;
const passText = (extra = {}) => JSON.stringify({ verdict: "pass", pr: 42, head_sha: HEAD, summary: "ok", notes: [], ...extra });
const clear = async ({ headRefOid }) => ({ head: headRefOid, refusal: null, atHead: ["pass"], earlierFails: [] });

test("a pass or pass-notes verdict reads with the checks a fail's does, and takes no issue numbers", () => {
  assert.deepEqual(readVerdict(PASS, passText()), { pr: 42, head: HEAD, verdict: "pass" });
  assert.deepEqual(readVerdict(`${PASS}-notes`, passText({ verdict: "pass-notes" })), { pr: 42, head: HEAD, verdict: "pass-notes" });
  assert.equal(readVerdict(`${PASS}-notes-79b4cc554b80dca6`, passText({ verdict: "pass-notes", head_ref: "feat/x" })).verdict, "pass-notes");
  for (const [name, text] of [
    [PASS, passText({ verdict: "pass-notes" })],
    [`${PASS}-notes`, passText()],
    [PASS, passText({ verdict: "fail" })],
    [PASS, passText({ pr: 43 })],
    [PASS, passText({ head_sha: OLD })],
    [`${PASS}-79b4cc554b80dca6`, passText({ head_ref: "feat/other" })],
    [`${PASS}-i7`, passText({ linked_issues: [{ number: 7 }] })],
    [`pr-verify-42-${HEAD}-passed`, passText()],
    [NAME, passText()],
  ]) {
    assert.throws(() => readVerdict(name, text), name);
  }
});

test("a stale fail-note thread is an open verifier note from another head, and nothing else", () => {
  assert.deepEqual(
    staleVerifyNotes(
      [
        thread("PRRT_old"),
        thread("PRRT_resolved", { resolved: true }),
        thread("PRRT_same", { body: noteBody(HEAD), commit: HEAD }),
        thread("PRRT_other_author", { author: 209825114 }),
        thread("PRRT_no_marker", { body: "A plain comment." }),
        thread("PRRT_no_commit", { commit: null }),
      ],
      HEAD,
    ),
    ["PRRT_old"],
  );
});

test("a fail-note thread at the head is stale only when the FAIL there was superseded", () => {
  const threads = [thread("PRRT_old"), thread("PRRT_same", { body: noteBody(HEAD), commit: HEAD }), thread("PRRT_same_done", { body: noteBody(HEAD), commit: HEAD, resolved: true })];
  assert.deepEqual(staleVerifyNotes(threads, HEAD, { supersededHead: HEAD }), ["PRRT_old", "PRRT_same"]);
  assert.deepEqual(staleVerifyNotes(threads, HEAD, { supersededHead: OLD }), ["PRRT_old"]);
  assert.deepEqual(staleVerifyNotes(threads, HEAD, {}), ["PRRT_old"]);
});

test("a pass names its head only when the PR is open at it and holds an open fail-note thread", async () => {
  const run = async ({ pull = {}, threads = [thread("PRRT_old")], name = PASS, text = passText() } = {}) => {
    const dir = tempDir("verify-notes-");
    const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: name, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
    writeFileSync(env.VERDICT_FILE, text);
    writeFileSync(env.GITHUB_OUTPUT, "");
    const api = { ...fakeApi({ pull, labels: ["pr-verify-failed"] }), listThreads: async () => threads, resolveThread: async () => assert.fail("post-verify-notes resolves nothing") };
    await main(env, { api, log: () => {} });
    assert.deepEqual(api.created, []);
    assert.deepEqual(api.writes, [], "a lanes App PR's label is not this job's");
    return readFileSync(env.GITHUB_OUTPUT, "utf8");
  };
  assert.equal(await run(), `pass-head-sha=${HEAD}\n`);
  assert.equal(await run({ name: `${PASS}-notes`, text: passText({ verdict: "pass-notes" }) }), `pass-head-sha=${HEAD}\n`);
  assert.equal(await run({ threads: [thread("PRRT_same", { body: noteBody(HEAD), commit: HEAD })] }), `pass-head-sha=${HEAD}\n`, "a note on the passing head");
  assert.equal(await run({ threads: [thread("PRRT_same", { body: noteBody(HEAD), commit: HEAD, resolved: true })] }), "", "a resolved note on the passing head");
  assert.equal(await run({ threads: [thread("PRRT_other", { author: 209825114 }), thread("PRRT_plain", { body: "x" })] }), "", "not a verifier note");
  assert.equal(await run({ threads: [] }), "", "no thread");
  assert.equal(await run({ pull: { head: { sha: OLD } } }), "", "the PR moved past the passing head");
  assert.equal(await run({ pull: { state: "closed" } }), "", "a closed PR");
});

test("a pass on a person's PR at its head removes pr-verify-failed and names no head", async () => {
  const run = async ({ pull = {}, labels = ["ci", "pr-verify-failed"], name = PASS, text = passText() } = {}) => {
    const dir = tempDir("verify-notes-");
    const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: name, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
    writeFileSync(env.VERDICT_FILE, text);
    writeFileSync(env.GITHUB_OUTPUT, "");
    const api = { ...fakeApi({ pull: { user: { id: PERSON }, ...pull }, labels }), listThreads: async () => [thread("PRRT_old")] };
    await main(env, { api, verify: clear, log: () => {} });
    assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), "", "no pass-only round");
    return api.writes;
  };
  assert.deepEqual(await run(), [{ op: "unlabel", pr: 42, name: "pr-verify-failed" }]);
  assert.deepEqual(await run({ name: `${PASS}-notes`, text: passText({ verdict: "pass-notes" }) }), [{ op: "unlabel", pr: 42, name: "pr-verify-failed" }]);
  assert.deepEqual(await run({ labels: ["ci"] }), [], "no label to remove");
  assert.deepEqual(await run({ pull: { head: { sha: OLD } } }), [], "the PR moved past the passing head");
  assert.deepEqual(await run({ pull: { state: "closed" } }), [], "a closed PR");
});

test("a pass on a person's PR marks its fail comment superseded, naming the passing head, once", async () => {
  const run = async ({ pull = {}, issueComments = [], labels = ["pr-verify-failed"] } = {}) => {
    const dir = tempDir("verify-notes-");
    const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: PASS, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
    writeFileSync(env.VERDICT_FILE, passText());
    writeFileSync(env.GITHUB_OUTPUT, "");
    const api = fakeApi({ pull: { user: { id: PERSON }, ...pull }, issueComments, labels });
    await main(env, { api, verify: clear, log: () => {} });
    assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), "", "no pass-only round");
    return api.writes;
  };
  const failed = { id: 9, user: { id: ACTIONS_BOT }, body: personBody(OLD_HEAD) };
  const strangers = [
    { id: 7, user: { id: PERSON }, body: personBody(OLD_HEAD) },
    { id: 8, user: { id: ACTIONS_BOT }, body: "A plain comment." },
  ];
  const writes = await run({ issueComments: [...strangers, failed] });
  assert.deepEqual(
    writes.map(({ op, id, name }) => ({ op, id, name })),
    [
      { op: "unlabel", id: undefined, name: "pr-verify-failed" },
      { op: "update", id: 9, name: undefined },
    ],
  );
  const [first, heading, blank, verdictLine, ...bulletLines] = writes[1].body.split("\n");
  assert.equal(first, VERIFY_NOTE_MARKER, "a later fail still finds the comment to update in place");
  assert.equal(heading, "### pr-verify / verify note");
  assert.equal(blank, "");
  assert.equal(verdictLine, `Superseded: the verifier passed head \`${HEAD}\` (pass), so an earlier fail no longer holds this pull request.`);
  assert.deepEqual(bulletLines, ["- This comment's edit history keeps the fail."]);
  assert.doesNotMatch(writes[1].body, new RegExp(OLD_HEAD), "the failed head's text is gone");
  assert.deepEqual(await run({ issueComments: [{ ...failed, body: writes[1].body }], labels: [] }), [], "a re-run changes nothing");
  assert.deepEqual(await run({ issueComments: strangers, labels: [] }), [], "no fail comment to supersede");
  const unread = { ...fakeApi({ pull: { user: { id: PERSON }, comments: 0 } }), listIssueComments: async () => assert.fail("no PR comment, no fail comment") };
  const dir = tempDir("verify-notes-");
  const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: PASS, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
  writeFileSync(env.VERDICT_FILE, passText());
  writeFileSync(env.GITHUB_OUTPUT, "");
  await main(env, { api: unread, log: () => {} });
  assert.deepEqual(unread.writes, []);
  assert.deepEqual(await run({ pull: { head: { sha: OLD } }, issueComments: [failed] }), [], "the PR moved past the passing head");
});

test("a pass reads the labels and review comment count from the pull request read, not with calls of its own", async () => {
  const run = async (pull) => {
    const dir = tempDir("verify-notes-");
    const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: PASS, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
    writeFileSync(env.VERDICT_FILE, passText());
    writeFileSync(env.GITHUB_OUTPUT, "");
    const api = {
      ...fakeApi({ pull }),
      listLabels: async () => assert.fail("the labels come with the pull request"),
      listThreads: async () => assert.fail("no review comment, no fail-note thread"),
    };
    await main(env, { api, verify: clear, log: () => {} });
    return { writes: api.writes, out: readFileSync(env.GITHUB_OUTPUT, "utf8") };
  };
  assert.deepEqual(await run({ user: { id: PERSON }, labels: [{ name: "ci" }, { name: "pr-verify-failed" }] }), { writes: [{ op: "unlabel", pr: 42, name: "pr-verify-failed" }], out: "" });
  assert.deepEqual(await run({ user: { id: PERSON }, labels: [{ name: "ci" }] }), { writes: [], out: "" });
  assert.deepEqual(await run({ review_comments: 0 }), { writes: [], out: "" });
});

test("a person's PR fail reads the label from the pull request read", async () => {
  const dir = tempDir("verify-notes-");
  const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: NAME, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
  writeFileSync(env.VERDICT_FILE, verdictText());
  writeFileSync(env.GITHUB_OUTPUT, "");
  const api = { ...fakeApi({ pull: { user: { id: PERSON }, labels: [{ name: "pr-verify-failed" }] } }), listLabels: async () => assert.fail("the labels come with the pull request") };
  await main(env, { api, log: () => {} });
  assert.deepEqual(ops(api), ["comment"], "labeled already: the comment alone");
});

test("a pass on a person's PR keeps pr-verify-failed while the verdict reader refuses its head on a FAIL", async () => {
  const BASE = "d".repeat(40);
  const EARLIER = ["1".repeat(40), "2".repeat(40)];
  const failed = { id: 9, user: { id: ACTIONS_BOT }, body: personBody(EARLIER[1]) };
  const run = async ({ verify, labels = ["pr-verify-failed"], issueComments = [failed] } = {}) => {
    const dir = tempDir("verify-notes-");
    const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: PASS, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
    writeFileSync(env.VERDICT_FILE, passText());
    writeFileSync(env.GITHUB_OUTPUT, "");
    const api = fakeApi({ pull: { user: { id: PERSON }, base: { sha: BASE } }, issueComments, labels });
    const lines = [];
    await main(env, { api, verify, log: (line) => lines.push(line) });
    assert.equal(readFileSync(env.GITHUB_OUTPUT, "utf8"), "", "no pass-only round");
    return { writes: api.writes, lines };
  };
  const asked = [];
  const earlier = async (pull) => {
    asked.push(pull);
    return { head: HEAD, refusal: "verify:earlier-fail", atHead: ["pass"], earlierFails: EARLIER };
  };
  const { writes } = await run({ verify: earlier });
  assert.deepEqual(asked, [{ number: 42, headRefOid: HEAD, baseRefOid: BASE }], "the gate's reader judges the passing head against the pull request's base");
  assert.deepEqual(
    writes.map(({ op, id }) => ({ op, id })),
    [{ op: "update", id: 9 }],
    "the label stays and the fail comment is rewritten in place",
  );
  const body = writes[0].body;
  assert.equal(body.split("\n")[0], VERIFY_NOTE_MARKER, "a later verdict still finds the comment");
  assert.match(body, new RegExp(`passed head \`${HEAD}\` \\(pass\\)`));
  assert.match(body, /`verify:earlier-fail`/);
  assert.match(body, new RegExp(`failed heads \`${EARLIER[0]}\`, \`${EARLIER[1]}\``));
  assert.match(body, /approving review of this head by a person on the trusted-actor list/);
  assert.match(body, /new head whose change differs/);
  assert.doesNotMatch(body, /Superseded/);
  assert.deepEqual((await run({ verify: earlier, issueComments: [{ ...failed, body }] })).writes, [], "a re-run changes nothing");
  assert.deepEqual(
    (await run({ verify: earlier, issueComments: [] })).writes.map(({ op }) => op),
    ["comment"],
    "no fail comment yet: one is posted",
  );
  const atHead = async () => ({ head: HEAD, refusal: "verify:fail", atHead: ["fail", "pass"], earlierFails: [] });
  assert.match((await run({ verify: atHead })).writes[0].body, new RegExp(`failed head \`${HEAD}\``), "a FAIL at the head names the head");
});

test("a pass on a person's PR lifts pr-verify-failed when the verdict reader holds nothing on a FAIL", async () => {
  const run = async (verify, labels = ["pr-verify-failed"]) => {
    const dir = tempDir("verify-notes-");
    const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: PASS, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
    writeFileSync(env.VERDICT_FILE, passText());
    writeFileSync(env.GITHUB_OUTPUT, "");
    const api = fakeApi({ pull: { user: { id: PERSON }, base: { sha: "d".repeat(40) } }, labels });
    const lines = [];
    await main(env, { api, verify, log: (line) => lines.push(line) });
    return { writes: api.writes.map(({ op }) => op), lines };
  };
  for (const refusal of ["verify:spec-changed", "verify:unreadable", null]) {
    assert.deepEqual((await run(async () => ({ head: HEAD, refusal, atHead: ["pass"], earlierFails: [] }))).writes, ["unlabel"], `${refusal} is no FAIL hold`);
  }
  assert.deepEqual((await run(async () => ({ head: OLD, refusal: "verify:earlier-fail", earlierFails: [OLD_HEAD] }))).writes, ["unlabel"], "a read at another head");
  const broken = await run(async () => {
    throw new Error("babysit_verify_evidence.py exited 1");
  });
  assert.deepEqual(broken.writes, ["unlabel"], "the gate holds a pull request it cannot judge on nothing, so neither does the label");
  assert.ok(broken.lines.some((line) => line.startsWith("::warning::#42: the verdict reader could not judge")));
  assert.deepEqual((await run(async () => assert.fail("no label, no reader read"), [])).writes, []);
});

test("a rate-limited verdict read fails the step and leaves the label and comment alone", async () => {
  const dir = tempDir("verify-notes-");
  const env = { GITHUB_TOKEN: "t", GITHUB_REPOSITORY: "o/r", GITHUB_OUTPUT: join(dir, "out"), ARTIFACT_NAME: PASS, VERDICT_FILE: join(dir, "verdict.json"), APP_SENDER_ID: String(APP) };
  writeFileSync(env.VERDICT_FILE, passText());
  writeFileSync(env.GITHUB_OUTPUT, "");
  const api = fakeApi({ pull: { user: { id: PERSON }, base: { sha: "d".repeat(40) } }, labels: ["pr-verify-failed"] });
  const verify = async () => {
    throw new ReaderRateLimited("#42's verifier read", "");
  };
  await assert.rejects(main(env, { api, verify, log: () => {} }), ReaderRateLimited);
  assert.deepEqual(api.writes, []);
});

test("verify-notes runs the merge gate's verdict reader with the trusted-author arguments, under its own name", async () => {
  const calls = [];
  const spawn = (command, args, options) => {
    calls.push({ command, args, caller: options.env.BABYSIT_VERIFY_CALLER });
    return { status: 0, stdout: `${JSON.stringify({ head: HEAD, refusal: null })}\n`, stderr: 'babysit-gh-calls {"calls":{"api GET repos/o/r/actions/artifacts":3},"total":3}\n' };
  };
  const logged = [];
  const log = console.log;
  console.log = (line) => logged.push(line);
  try {
    await pythonVerify({ GITHUB_REPOSITORY: "o/r" }, { spawn, clock: () => 0, lane: false, caller: "verify-notes.mjs" })({ number: 42, headRefOid: HEAD, baseRefOid: "d".repeat(40) });
  } finally {
    console.log = log;
  }
  assert.deepEqual(calls, [
    {
      command: "python3",
      args: [".base/plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence.py", "evidence", "--shared-listing", "--repo", "o/r", "--base-sha", "d".repeat(40), "42", HEAD],
      caller: "verify-notes.mjs",
    },
  ]);
  assert.equal(logged[0], "verify-notes: #42 calls=3 github-token=0 paginated=0 ms=0", "the reader's REST cost is in the step log");
});
