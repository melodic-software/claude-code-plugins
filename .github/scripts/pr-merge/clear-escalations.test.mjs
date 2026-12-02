// test-scope: .github/workflows/*.yml
import assert from "node:assert/strict";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

import { workflowText } from "../lib/workflow-text.mjs";
import { main, MENDED_OUTPUT, NATIVE_READS_PER_RUN, REQUIRED_SUITE_MARKER, SESSION_CHECKS_PER_RUN } from "./clear-escalations.mjs";
import { refusalBody, unblockHold } from "./enable-auto-merge.mjs";
import { unblockStops } from "./merge-holds.mjs";
import { escalationActivity, escalationRoute, ROUTES } from "../pr-unblock/escalation-routes.mjs";
import { CREDENTIAL_HOLD, SIGNED_COMMITS_HOLD } from "../pr-unblock/gate-source.mjs";

const REPO = "melodic-software/claude-code-plugins";
const BOT = { login: "melodic-automation-lanes[bot]", type: "Bot" };
const OWNER = { login: "kyle-sexton", id: 153232337, type: "User" };
const CLAUDE_BOT = { login: "claude[bot]", type: "Bot" };
const CODEX_BOT = { login: "chatgpt-codex-connector[bot]", type: "Bot" };
const ACTIONS_BOT = { login: "github-actions[bot]", type: "Bot" };
const MAIN = "a".repeat(40);
const HEAD = "b".repeat(40);
const KEY = "c".repeat(40);
const STRICT = fileURLToPath(new URL("./fixtures/escalation-holds-on.json", import.meta.url));
const ENV = { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRACKER_CONFIG: "/nonexistent/work-items.yaml", RESOLVED_CONFIG: STRICT };

const escalationBody = (reason, codeLabel = "Lane code") =>
  `<!-- work-items:escalation lane=pr-unblock kind=escalated -->\n<!-- pr-unblock resume-key=${KEY} -->\n### pr-unblock / report-escalation\nHeld for a person: why.\n\n- ${codeLabel}: \`${reason}\`\n- Resume key: \`${KEY}\` (the head the lane stopped on)\n- To resume: deal with the reason above.\n`;
const labeled = (actor, at) => ({ event: "labeled", actor, label: { name: "needs-human" }, created_at: at });
const commented = (user, body, at, updatedAt = at) => ({ event: "commented", user, actor: user, body, created_at: at, updated_at: updatedAt });
const escalated = (reason = "workflow-staged", { user = BOT, at = "2026-10-18T10:00:05Z" } = {}) => commented(user, escalationBody(reason), at);

const REQUIRED_SUITES = [500, 501];
const check = (name, conclusion, { id = 1, slug = "github-actions", suite = 500 } = {}) => ({ id, name, status: "completed", conclusion, app: { slug }, check_suite: { id: suite } });
const RED = [check("test-node", "failure")];
const threadPage = (nodes, hasNextPage = false) => ({ nodes, pageInfo: { hasNextPage, endCursor: hasNextPage ? "next" : null } });
function world({ timeline, mainFiles = [{ filename: "README.md" }], mergeable = false, pullFiles = [], reviewComments = [], reviews = [], threadsFail = false, reviewThreads = () => threadPage([]), author, headChecks = [], evidence = () => null, numbers = [7], headRepo = REPO, reader, listed = ["needs-human"], labels = ["needs-human"], sessionNumbers = [], statuses = [], keyStatuses = [], sessionThreads = [], edits = [], mergeBase, dotGithub = {} }) {
  const calls = [];
  const known = (number) => numbers.includes(number) || sessionNumbers.includes(number);
  const checks = async (method, path) => {
    calls.push({ method, path, token: "checks" });
    const statusHead = new RegExp(`^/repos/${REPO}/commits/([0-9a-f]{40})/statuses\\?`).exec(path)?.[1];
    if (statusHead === HEAD || statusHead === KEY) {
      const rows = statusHead === HEAD ? statuses : keyStatuses;
      if (rows instanceof Error) {
        throw rows;
      }
      return path.endsWith("page=1") ? rows : [];
    }
    if (headChecks instanceof Error) {
      throw headChecks;
    }
    if (path === `/repos/${REPO}/actions/workflows/pr-require-checks.yml/runs?head_sha=${HEAD}&per_page=100`) {
      return { workflow_runs: REQUIRED_SUITES.map((id) => ({ id: id * 10, check_suite_id: id })) };
    }
    const page = Number(new RegExp(`^/repos/${REPO}/commits/${HEAD}/check-runs\\?filter=all&per_page=100&page=(\\d+)$`).exec(path)?.[1]);
    assert.ok(page >= 1, path);
    return { check_runs: headChecks.slice((page - 1) * 100, page * 100) };
  };
  const reads = [];
  const verify = async (pull, rung) => {
    reads.push({ pull, rung });
    return evidence(pull);
  };
  const github = async (method, path, body) => {
    calls.push({ method, path, body });
    const route = path.replace(/[?&]per_page=100&page=\d+$/, "");
    if (method === "GET" && route === `/repos/${REPO}/git/ref/heads/main`) {
      return { ref: "refs/heads/main", object: { sha: MAIN } };
    }
    if (method === "GET" && route === `/repos/${REPO}/issues?state=open&labels=needs-human`) {
      return path.endsWith("page=1") ? numbers.map((number) => ({ number, pull_request: {}, labels: listed.map((name) => ({ name })) })) : [];
    }
    if (method === "GET" && route === `/repos/${REPO}/issues?state=open&labels=needs-session`) {
      return path.endsWith("page=1") ? sessionNumbers.map((number) => ({ number, pull_request: {}, labels: [{ name: "needs-session" }] })) : [];
    }
    const [, kind, number] = /^\/repos\/[^/]+\/[^/]+\/(issues|pulls)\/(\d+)(?:\/timeline)?$/.exec(route) ?? [];
    if (method === "GET" && kind === "issues" && route.endsWith("/timeline") && known(Number(number))) {
      return path.endsWith("page=1") ? timeline : [];
    }
    if (method === "GET" && kind === "pulls" && known(Number(number))) {
      return { number: Number(number), state: "open", user: author, base: { ref: "main", sha: MAIN }, head: { sha: HEAD, ref: "feat/x", repo: { full_name: headRepo } }, labels: labels.map((name) => ({ name })), mergeable };
    }
    if (method === "GET" && route === `/repos/${REPO}/compare/${HEAD}...${MAIN}`) {
      return { files: mainFiles, ...(mergeBase && { merge_base_commit: { sha: mergeBase } }) };
    }
    const dotRef = new RegExp(`^/repos/${REPO}/contents/\\.github\\?ref=([0-9a-f]{40})$`).exec(path)?.[1];
    if (method === "GET" && dotRef !== undefined) {
      if (!(dotRef in dotGithub)) {
        throw new Error(`GET ${path} failed with status 404`);
      }
      return structuredClone(dotGithub[dotRef]);
    }
    if (method === "GET" && route === `/repos/${REPO}/pulls/7/files`) {
      return path.endsWith("page=1") ? pullFiles : [];
    }
    const [, thread, kindOf] = /^\/repos\/[^/]+\/[^/]+\/pulls\/(\d+)\/(comments|reviews)(?:\?since=[^&]*)?$/.exec(route) ?? [];
    if (method === "GET" && numbers.includes(Number(thread))) {
      if (threadsFail === kindOf) {
        throw new Error(`GET ${path}: 502`);
      }
      const page = Number(/page=(\d+)$/.exec(path)[1]);
      return (kindOf === "comments" ? reviewComments : reviews).slice((page - 1) * 100, page * 100);
    }
    if (method === "POST" && path === "/graphql" && body.query.includes("userContentEdits")) {
      assert.deepEqual(body.variables, { o: "melodic-software", r: "claude-code-plugins", n: 8 });
      return { data: { repository: { pullRequest: { userContentEdits: { totalCount: edits.length, nodes: edits }, timelineItems: { filteredCount: 0, nodes: [] } } } } };
    }
    if (method === "POST" && path === "/graphql" && body.query.includes("root: comments")) {
      assert.deepEqual({ ...body.variables, after: undefined }, { owner: "melodic-software", name: "claude-code-plugins", number: 8, after: undefined });
      return { data: { repository: { pullRequest: { reviewThreads: threadPage(sessionThreads) } } } };
    }
    if (method === "POST" && path === "/graphql") {
      assert.deepEqual({ ...body.variables, after: undefined }, { owner: "melodic-software", name: "claude-code-plugins", number: 7, after: undefined });
      return { data: { repository: { pullRequest: { reviewThreads: reviewThreads(body.variables.after) } } } };
    }
    if (method === "POST" || method === "DELETE") {
      return null;
    }
    throw new Error(`unexpected ${method} ${path}`);
  };
  return { github, checks, verify, reader, reads, calls, writes: () => calls.filter((call) => call.method !== "GET" && call.path !== "/graphql") };
}

const run = async (w, env = {}) => {
  const logs = [];
  const original = console.log;
  console.log = (line) => logs.push(line);
  try {
    return { code: await main({ env: { ...ENV, ...env }, github: w.github, checks: w.checks, verify: w.verify, reader: w.reader }), logs };
  } finally {
    console.log = original;
  }
};

test("an App-set needs-human whose workflow-staged reason cleared comes off with one comment", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  const { code } = await run(w);
  assert.equal(code, 0);
  const [comment, removal] = w.writes();
  assert.equal(w.writes().length, 2);
  assert.equal(comment.method, "POST");
  assert.equal(comment.path, `/repos/${REPO}/issues/7/comments`);
  assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=workflow-staged head=${HEAD} -->`);
  assert.match(comment.body.body, /`workflow-staged`/);
  assert.match(comment.body.body, new RegExp(`\`${HEAD}\``));
  assert.deepEqual(removal, { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("a hold comment that labels its lane code `- Reason:` clears the same way", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), commented(BOT, escalationBody("workflow-staged", "Reason"), "2026-10-18T10:00:05Z")] });
  assert.equal((await run(w)).code, 0);
  assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=workflow-staged head=${HEAD} -->`);
  assert.equal(w.writes().length, 2, "the cleared comment, then the label removal");
});

test("main's tip the job resolved with git ls-remote (MAIN_TIP_SHA) is used, not read again; any other value reads it", async () => {
  const tipReads = (w) => w.calls.filter((call) => call.method === "GET" && call.path === `/repos/${REPO}/git/ref/heads/main`).length;
  const given = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  assert.equal((await run(given, { MAIN_TIP_SHA: MAIN })).code, 0);
  assert.equal(tipReads(given), 0, "no REST read of main's tip when the job passed it in");
  assert.equal(given.writes().length, 2, "the same comment and label removal as with the read");
  assert.ok(given.calls.some((call) => call.path === `/repos/${REPO}/compare/${HEAD}...${MAIN}`), "the compare names the tip passed in");
  for (const value of [undefined, "", "main", MAIN.slice(1)]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
    assert.equal((await run(w, { MAIN_TIP_SHA: value })).code, 0);
    assert.equal(tipReads(w), 1, `MAIN_TIP_SHA=${value} falls back to one read of main's tip`);
  }
});

test("an App-set needs-human on an item flagged security: outside-actor is never removed", async () => {
  const flagged = ["needs-human", "security: outside-actor"];
  for (const [listed, labels] of [
    [flagged, flagged],
    [["needs-human"], flagged],
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated()], listed, labels });
    const { code, logs } = await run(w);
    assert.equal(code, 0);
    assert.deepEqual(w.writes(), []);
    assert.ok(logs.some((line) => /#7 kept: .*security: outside-actor/.test(line)), logs.join("\n"));
  }
});

test("a needs-human a person added is kept", async () => {
  const w = world({ timeline: [labeled(OWNER, "2026-10-18T10:00:00Z"), escalated()] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("an App-set needs-human is kept while main still changes a workflow", async () => {
  const w = world({
    timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated()],
    mainFiles: [{ filename: "README.md" }, { filename: ".github/workflows/pr-merge.yml" }],
  });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("an App-set needs-human a person removed and added back is kept", async () => {
  const w = world({
    timeline: [
      labeled(BOT, "2026-10-18T10:00:00Z"),
      escalated(),
      { event: "unlabeled", actor: OWNER, label: { name: "needs-human" }, created_at: "2026-10-18T11:00:00Z" },
      labeled(OWNER, "2026-10-18T11:00:10Z"),
    ],
  });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("an escalation marker a person wrote is never read for a reason", async () => {
  const w = world({
    timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("workflow-staged", { user: OWNER })],
  });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

const reviewed = (user, at) => ({ event: "reviewed", user, state: "commented", body: "Review.", submitted_at: at });
const lineCommented = (user, at) => ({ event: "line-commented", comments: [{ user, body: "Nit.", created_at: at }] });
const commitCommented = (user, at) => ({ event: "commit-commented", comments: [{ user, body: "On this commit.", created_at: at }] });

test("a person's comment, review, or review comment after the label keeps it", async () => {
  for (const spoke of [
    commented(OWNER, "Leave this for a person.", "2026-10-18T12:00:00Z"),
    reviewed(OWNER, "2026-10-18T12:00:00Z"),
    lineCommented(OWNER, "2026-10-18T12:00:00Z"),
    commitCommented(OWNER, "2026-10-18T12:00:00Z"),
    commented(null, "Ghost author.", "2026-10-18T12:00:00Z"),
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), spoke] });
    await run(w);
    assert.deepEqual(w.writes(), [], spoke.event);
  }
});

function switchesOff() {
  const file = join(TRUSTED_DIR, "resolved-off.json");
  writeFileSync(file, JSON.stringify({ merge: { "escalation-freeze-on-comment": false, "escalation-trusted-push": false } }));
  return { RESOLVED_CONFIG: file };
}

test("with merge.escalation-freeze-on-comment false, a person's comment, review or reply after the label keeps nothing, and the run logs it", async () => {
  for (const spoke of [commented(OWNER, "Leave this for a person.", "2026-10-18T12:00:00Z"), reviewed(OWNER, "2026-10-18T12:00:00Z")]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), spoke] });
    const { logs } = await run(w, switchesOff());
    assert.equal(w.writes().length, 2, spoke.event);
    assert.ok(logs.some((line) => line === "clear-escalations: #7 kyle-sexton commented or reviewed after needs-human went on, but merge.escalation-freeze-on-comment is off, so that keeps nothing"), logs.join("\n"));
  }
});

const BOT_THREAD = { id: 101, user: ACTIONS_BOT, body: "Finding.", pull_request_review_id: 201, created_at: "2026-10-18T09:00:00Z", updated_at: "2026-10-18T09:00:00Z" };
const reply = (user, at, updatedAt = at) => ({ id: 102, user, body: "Wait on this.", pull_request_review_id: 202, in_reply_to_id: 101, created_at: at, updated_at: updatedAt });
const BOT_REVIEW = { id: 201, user: ACTIONS_BOT, state: "COMMENTED", body: "**claude-review**: 1 inline finding(s)", submitted_at: "2026-10-18T09:00:00Z" };
const replyReview = (user, at) => ({ id: 202, user, state: "COMMENTED", body: "", submitted_at: at });

test("a person's reply inside a bot's review thread after the label keeps it, though the timeline shows none", async () => {
  const w = world({
    timeline: [reviewed(ACTIONS_BOT, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()],
    reviewComments: [BOT_THREAD, reply(OWNER, "2026-10-18T12:00:00Z")],
    reviews: [BOT_REVIEW, replyReview(OWNER, "2026-10-18T12:00:00Z")],
  });
  const { logs } = await run(w);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.includes("clear-escalations: #7 kept: kyle-sexton commented or reviewed after needs-human went on"), logs.join("\n"));
});

test("an AI review or another bot's comment after the label does not keep it", async () => {
  for (const spoke of [
    reviewed(CLAUDE_BOT, "2026-10-18T12:00:00Z"),
    lineCommented(CLAUDE_BOT, "2026-10-18T12:00:00Z"),
    commitCommented(CLAUDE_BOT, "2026-10-18T12:00:00Z"),
    commented(CODEX_BOT, "Codex review: no issues.", "2026-10-18T12:00:00Z"),
    commented(ACTIONS_BOT, "CI summary.", "2026-10-18T12:00:00Z"),
    commented(BOT, "A lane note.", "2026-10-18T12:00:00Z"),
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), spoke] });
    await run(w);
    assert.equal(w.writes().at(-1)?.method, "DELETE", `${spoke.event} ${spoke.user?.login ?? spoke.comments?.[0].user.login}`);
  }
});

test("an earlier escalation a person decides keeps the label when a later one would clear", async () => {
  const w = world({
    timeline: [
      labeled(BOT, "2026-10-18T10:00:00Z"),
      escalated("feedback-disputed"),
      escalated("feedback-protected-path", { at: "2026-10-18T14:00:00Z" }),
    ],
    pullFiles: [{ filename: "README.md" }],
  });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("an App label with no escalation right after it is kept", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("workflow-staged", { at: "2026-10-18T11:00:00Z" })] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a pr-merge escalation by the App after the label keeps it", async () => {
  for (const marker of [
    "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-verify-escalation -->",
    "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-dependabot-major -->",
    "<!-- some-future-lane-marker -->",
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), commented(BOT, `${marker}\nUnattended merge: held.`, "2026-10-18T12:00:00Z")] });
    await run(w);
    assert.deepEqual(w.writes(), [], marker);
  }
});

test("an App comment written before the label and edited after it with another marker keeps it", async () => {
  const marker = "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-verify-escalation -->";
  const edited = commented(BOT, `${marker}\nUnattended merge: held.`, "2026-10-18T09:00:00Z", "2026-10-18T12:00:00Z");
  const w = world({ timeline: [edited, labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a reason a person decides is never cleared", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("feedback-round-cap")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a label for a reason now routed to a failing status: fix-ci comes off on a red head, others stay after the head moves", async () => {
  for (const reason of ["ci-fix-escalated", "ci-fix-round-cap"]) {
    const atHead = commented(BOT, escalationBody(reason).replaceAll(KEY, HEAD), "2026-10-18T10:00:05Z");
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), atHead], headChecks: RED });
    await run(w);
    assert.equal(w.writes().at(-1)?.method, "DELETE", reason);
    assert.match(w.writes()[0].body.body, new RegExp(`\`${reason}\``));
  }
  const others = Object.keys(ROUTES).filter(
    (reason) =>
      escalationRoute(reason) === "fail" &&
      escalationActivity(reason) !== "fix-ci" &&
      !["unresolved-conflict", "workflow-staged", "protected-path-conflict", "feedback-protected-path", "feedback-not-landed"].includes(reason),
  );
  assert.ok(others.includes("feedback-untaken-threads") && others.includes("unexpected-path-staged"));
  assert.deepEqual(
    others.filter((reason) => escalationActivity(reason) === "review-dependency"),
    ["dependency-round-cap", "dependency-invalid", "dependency-fix-not-landed", "dependency-pin-invalid", "dependency-pin-not-applied", "dependency-pin-protected-path", "dependency-escalate-none", "dependency-config-unreadable", "dependency-files-truncated", "dependency-fix-refused", "dependency-control-uncited", "dependency-workflow-unpinned"],
    "only dependency-security-close, dependency-escalate and dependency-escalate-<owner reason> hold for a person",
  );
  for (const reason of others) {
    const atHead = commented(BOT, escalationBody(reason).replaceAll(KEY, HEAD), "2026-10-18T10:00:05Z");
    const same = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), atHead], headChecks: RED });
    await run(same);
    assert.deepEqual(same.writes(), [], `${reason} on the head it stopped on`);
    const moved = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(reason)], headChecks: RED });
    const { logs } = await run(moved);
    assert.deepEqual(moved.writes(), [], `${reason} after the head moved`);
    assert.ok(logs.some((line) => line.includes("one a person decides")), reason);
  }
});

const LANE_AUTHOR = { __typename: "Bot", login: "melodic-automation-lanes" };
const PERSON_AUTHOR = { __typename: "User", login: "kyle-sexton" };
const reviewThread = (isResolved, authors, totalCount = authors.length) => ({ isResolved, comments: { totalCount, nodes: authors.map((author) => ({ author })) } });
const notLanded = (head = KEY) => commented(BOT, escalationBody("feedback-not-landed").replaceAll(KEY, head), "2026-10-18T10:00:05Z");

test("feedback-not-landed stays on the head the lane's fix did not reach", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded(), notLanded(HEAD)] });
  const { logs } = await run(w);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.some((line) => line.includes("feedback-not-landed still holds") && line.includes("did not reach")), logs.join("\n"));
  assert.ok(!w.calls.some((call) => call.path === "/graphql"));
});

test("feedback-not-landed stays while a review thread the lane replied to is unresolved", async () => {
  const w = world({
    timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded()],
    reviewThreads: (after) => (after === null ? threadPage([reviewThread(true, [LANE_AUTHOR])], true) : threadPage([reviewThread(false, [PERSON_AUTHOR, LANE_AUTHOR])])),
  });
  const { logs } = await run(w);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.some((line) => line.includes("1 unresolved review thread(s) carry a lanes App comment")), logs.join("\n"));
});

test("feedback-not-landed stays when its review thread listing may be cut short", async () => {
  for (const [label, reviewThreads] of [
    ["more pages than are read", () => threadPage([], true)],
    ["an open thread with more comments than listed", () => threadPage([reviewThread(false, [PERSON_AUTHOR], 101)])],
    ["a thread whose state did not read", () => threadPage([reviewThread(null, [PERSON_AUTHOR])])],
    ["no thread connection", () => null],
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded()], reviewThreads });
    const { logs } = await run(w);
    assert.deepEqual(w.writes(), [], label);
    assert.ok(logs.some((line) => line.includes("may be cut short")), label);
  }
});

test("feedback-not-landed stays when a person spoke after the label, on the timeline or in a review thread", async () => {
  for (const [label, extra] of [
    ["timeline comment", { timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded(), commented(OWNER, "Leave this for me.", "2026-10-18T12:00:00Z")] }],
    ["thread reply", { timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded()], reviewComments: [BOT_THREAD, reply(OWNER, "2026-10-18T12:00:00Z")] }],
  ]) {
    const w = world(extra);
    const { logs } = await run(w);
    assert.deepEqual(w.writes(), [], label);
    assert.ok(logs.includes("clear-escalations: #7 kept: kyle-sexton commented or reviewed after needs-human went on"), label);
  }
});

test("a fix-ci label comes off only while the head's own checks read failed", async () => {
  const timeline = [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")];
  for (const [label, headChecks, cleared] of [
    ["red", RED, true],
    ["timed out", [check("test-bash (1/4)", "timed_out")], true],
    ["cancelled", [check("test-node", "cancelled")], true],
    ["green", [check("test-node", "success"), check("lint", "success", { id: 2 })], false],
    ["only ci-status red", [check("ci-status", "failure"), check("test-node", "success", { id: 2 })], false],
    ["a skip", [check("test-node", "skipped")], false],
    ["no checks", [], false],
    ["another app's failure", [check("test-node", "failure", { slug: "someone-else" })], false],
    ["read fails", new Error("HTTP 502"), false],
    ["only pr-test-platforms red", [check("test-windows", "failure", { suite: 900 }), check("test-node", "success", { id: 2 })], false],
    ["a failed lane with a newer skipped duplicate", [check("test-node", "failure"), check("test-node", "skipped", { id: 2, suite: 501 })], true],
  ]) {
    const w = world({ timeline, headChecks });
    const { code } = await run(w);
    assert.equal(code, 0, label);
    assert.equal(w.writes().at(-1)?.method === "DELETE", cleared, label);
    assert.ok(w.calls.filter((call) => call.token === "checks").length <= 2, label);
  }
});

const requiredRunsReads = (w) => w.calls.filter((call) => call.path.startsWith(`/repos/${REPO}/actions/workflows/pr-require-checks.yml/runs?`)).length;
const RECORDED = JSON.parse(readFileSync(new URL("./fixtures/clear-escalations-head-check-runs.json", import.meta.url), "utf8")).check_runs;
const LIVE_SUITE = 124682814960;
const LABELED_SUITE = 124682695859;
const isMarker = (run) => run.name === REQUIRED_SUITE_MARKER.name;

test("the Mark Lanes check run names pr-require-checks' suites, so the workflow-runs read is skipped", async () => {
  const timeline = [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")];
  for (const [label, headChecks, cleared, reads] of [
    ["recorded head: Test Selection (0) failed in the live suite, beside a cancelled and a labeled-event suite", RECORDED, true, 0],
    ["recorded head listed oldest first", [...RECORDED].reverse(), true, 0],
    ["recorded labeled-event suite alone: its skipped Mark Lanes still names it, and only its CI Status failed", RECORDED.filter((run) => run.check_suite.id === LABELED_SUITE), false, 0],
    ["recorded head without the live suite's Mark Lanes: its failure is not pr-require-checks'", RECORDED.filter((run) => !(isMarker(run) && run.check_suite.id === LIVE_SUITE)), false, 0],
    ["recorded head with its failure moved to the Windows workflow's suite: no pr-require-checks job fails", RECORDED.map((run) => (run.conclusion === "failure" && run.name !== "CI Status" ? { ...run, check_suite: { id: 124682814962 } } : run)), false, 0],
    ["recorded head with every Mark Lanes from another app: the workflow-runs read decides", RECORDED.map((run) => (isMarker(run) ? { ...run, app: { slug: "someone-else" } } : run)), false, 1],
    ["hand-built, no live shape: no Mark Lanes run, red in a listed suite", RED, true, 1],
    ["hand-built, no live shape: no Mark Lanes run, green", [check("test-node", "success")], false, 1],
  ]) {
    const w = world({ timeline, headChecks });
    const { code } = await run(w);
    assert.equal(code, 0, label);
    assert.equal(w.writes().at(-1)?.method === "DELETE", cleared, `${label}: cleared`);
    assert.equal(requiredRunsReads(w), reads, `${label}: pr-require-checks runs reads`);
  }
});

test("the suite marker is pr-require-checks.yml's only Mark Lanes job, and it has no needs", () => {
  const dir = new URL("../../workflows/", import.meta.url);
  const workflow = workflowText(readFileSync(new URL("pr-require-checks.yml", dir), "utf8"));
  const job = workflow.job(REQUIRED_SUITE_MARKER.job);
  assert.equal(/^ {4}name: (.*)$/m.exec(job)?.[1], REQUIRED_SUITE_MARKER.name, "the mark-lanes job carries the marker's check-run name");
  assert.doesNotMatch(job, /^ {4}needs:/m, "mark-lanes starts with the run, so its check run exists before any job can fail");
  const named = readdirSync(dir)
    .filter((file) => /\.ya?ml$/.test(file))
    .flatMap((file) => [...readFileSync(new URL(file, dir), "utf8").matchAll(/^ {4}name: (.*)$/gm)].filter((match) => match[1].trim() === REQUIRED_SUITE_MARKER.name).map(() => file));
  assert.deepEqual(named, ["pr-require-checks.yml"], "no other workflow job carries the marker's name");
});

test("a reason still held for a person keeps the label beside a fail-routed one", async () => {
  for (const reason of ["feedback-uncertain", "feedback-question-security", "dependency-escalate", "dependency-security-close", "ci-fix-protected-path"]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(reason), escalated("ci-fix-escalated", { at: "2026-10-18T10:05:00Z" })] });
    await run(w);
    assert.deepEqual(w.writes(), [], reason);
  }
});

test("report-escalation.sh's lane-stopped comment since the label is the lane's own, not another marker", async () => {
  const w = world({
    timeline: [
      labeled(BOT, "2026-10-18T10:00:00Z"),
      escalated(),
      commented(BOT, "<!-- pr-unblock:lane-stopped activity=fix-ci -->\nStopped.", "2026-10-18T09:00:00Z", "2026-10-18T10:30:00Z"),
    ],
  });
  await run(w);
  assert.equal(w.writes().at(-1)?.method, "DELETE");
});

test("address-feedback's round record since the label is pr-unblock's own, not another marker", async () => {
  const round = commented(BOT, "<!-- pr-unblock:address-feedback-round -->\n<!-- pr-unblock:address-feedback-model-run 5000-1 -->\nRound 1.", "2026-10-18T10:30:00Z");
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), round] });
  await run(w);
  assert.equal(w.writes().at(-1)?.method, "DELETE");
  const odd = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), commented(BOT, "<!-- pr-unblock:address-feedback-model-run -->", "2026-10-18T10:30:00Z")] });
  await run(odd);
  assert.deepEqual(odd.writes(), [], "a model-run line with no run id");
});

test("a conflict reason clears only once GitHub reports the PR mergeable", async () => {
  const timeline = [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("unresolved-conflict")];
  const unknown = world({ timeline, mergeable: null });
  await run(unknown);
  assert.deepEqual(unknown.writes(), []);
  const clean = world({ timeline, mergeable: true });
  await run(clean);
  assert.equal(clean.writes().at(-1).method, "DELETE");
});

test("a sweep that finds its own comment for this head retries only the removal", async () => {
  const done = commented(BOT, `<!-- pr-pipeline needs-human-cleared reason=workflow-staged head=${HEAD} -->\nearlier`, "2026-10-18T12:00:00Z");
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), done] });
  await run(w);
  assert.deepEqual(
    w.writes().map((call) => call.method),
    ["DELETE"],
  );
});

const OLD = "d".repeat(40);
const verifyBody = (head) =>
  `<!-- babysit-merge-verify-escalation -->\nUnattended merge: the verifier verdict refuses \`verify:fail\` at head \`${head}\`. That refusal needs a human, who merges in person; the pr-merge lane will not merge this pull request.`;
const riskBody = (head) =>
  `<!-- babysit-merge-risk -->\nUnattended merge: risk **HIGH** at head \`${head}\`. Only LOW merges without a human. This pull request waits for one.\n\n\`\`\`text\nHIGH workflow-change: .github/workflows/ci.yml\n\`\`\``;
const mergeEscalated = (body) => [commented(BOT, body, "2026-10-18T09:59:58Z"), labeled(BOT, "2026-10-18T10:00:00Z")];

test("a pr-merge verify escalation at an old head comes off as head-moved, naming both heads", async () => {
  const w = world({ timeline: mergeEscalated(verifyBody(OLD)) });
  const { code } = await run(w);
  assert.equal(code, 0);
  const [comment, removal] = w.writes();
  assert.equal(w.writes().length, 2);
  assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
  assert.match(comment.body.body, /`head-moved`/);
  assert.match(comment.body.body, new RegExp(`\`${OLD}\``));
  assert.match(comment.body.body, new RegExp(`\`${HEAD}\``));
  assert.deepEqual(removal, { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("a pr-merge risk comment at an old head comes off as head-moved", async () => {
  const w = world({ timeline: mergeEscalated(riskBody(OLD)) });
  await run(w);
  assert.equal(w.writes().length, 2);
  assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
});

test("a pr-merge escalation at an old head comes off under lane-prs native and gate alike", async () => {
  for (const [lanePrs, author] of [["native", BOT], ["gate", BOT], ["native", OWNER]]) {
    const w = world({ timeline: mergeEscalated(riskBody(OLD)), author });
    await run(w, { LANE_PRS: lanePrs });
    assert.equal(w.writes().length, 2, lanePrs);
    assert.equal(w.writes()[1].method, "DELETE", lanePrs);
  }
  const current = world({ timeline: mergeEscalated(riskBody(HEAD)), author: BOT });
  await run(current, { LANE_PRS: "native" });
  assert.deepEqual(current.writes(), []);
});

test("a label put back under pr-merge's standing escalation comment is pr-merge's", async () => {
  const escalation = `<!-- work-items:escalation lane=pr-merge kind=escalated -->\n${riskBody(OLD)}`;
  const relabeled = [commented(BOT, escalation, "2026-10-18T08:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z")];
  const w = world({ timeline: relabeled, author: BOT });
  await run(w, { LANE_PRS: "native" });
  assert.equal(w.writes().length, 2);
  const unpaired = world({ timeline: [commented(BOT, riskBody(OLD), "2026-10-18T08:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z")], author: BOT });
  await run(unpaired, { LANE_PRS: "native" });
  assert.deepEqual(unpaired.writes(), []);
});

const sharedCopyBody = (head) =>
  `<!-- babysit-merge-shared-copy-escalation -->\nUnattended merge: the shared-library canonical \`lib/a.sh\` changed on \`main\` since merge base \`${OLD}\`, so the copies this pull request carries are stale at head \`${head}\`.`;

test("a pr-merge shared-copy escalation at an old head comes off as head-moved", async () => {
  const w = world({ timeline: mergeEscalated(sharedCopyBody(OLD)) });
  await run(w);
  assert.equal(w.writes().length, 2);
  assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
  assert.deepEqual(w.writes()[1], { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("a pr-merge shared-copy escalation at the current head is kept", async () => {
  const w = world({ timeline: mergeEscalated(sharedCopyBody(HEAD)) });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

const dependabotMajorBody = (head) =>
  `<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-dependabot-major -->\nUnattended merge: \`x(unreadable)\` is a major version update, one whose version cannot be read (\`(unreadable)\`), or one whose title and commit metadata disagree (\`(disagree)\`), at head \`${head}\`.`;

test("a pr-merge Dependabot-major escalation at an old head comes off as head-moved", async () => {
  const w = world({ timeline: mergeEscalated(dependabotMajorBody(OLD)) });
  await run(w);
  assert.equal(w.writes().length, 2);
  assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
});

test("a pr-merge Dependabot-major escalation at the current head is kept", async () => {
  const w = world({ timeline: mergeEscalated(dependabotMajorBody(HEAD)) });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a pr-merge escalation naming the current head is kept", async () => {
  for (const timeline of [
    mergeEscalated(verifyBody(HEAD)),
    mergeEscalated(riskBody(HEAD)),
    [commented(BOT, verifyBody(HEAD), "2026-10-18T09:59:58Z", "2026-10-18T12:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z")],
    [...mergeEscalated(verifyBody(OLD)), commented(BOT, riskBody(HEAD), "2026-10-18T12:00:00Z")],
  ]) {
    const w = world({ timeline });
    await run(w);
    assert.deepEqual(w.writes(), []);
  }
});

test("a comment after a pr-merge escalation's label keeps it", async () => {
  const w = world({ timeline: [...mergeEscalated(verifyBody(OLD)), commented(OWNER, "Leave this for a person.", "2026-10-18T12:00:00Z")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("another lane's marker beside a pr-merge escalation at an old head keeps it", async () => {
  for (const marker of [
    "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-dependabot-major -->",
    "<!-- work-items:escalation lane=work-loop kind=escalated -->",
  ]) {
    const w = world({ timeline: [...mergeEscalated(verifyBody(OLD)), commented(BOT, `${marker}\nheld`, "2026-10-18T10:00:05Z")] });
    await run(w);
    assert.deepEqual(w.writes(), [], marker);
  }
});

test("a pr-merge escalation whose head does not parse as 40-hex is kept", async () => {
  for (const head of ["d".repeat(39), "D".repeat(40), `${OLD}0`, ""]) {
    const w = world({ timeline: mergeEscalated(verifyBody(head)) });
    await run(w);
    assert.deepEqual(w.writes(), [], head);
  }
  const none = world({ timeline: mergeEscalated("<!-- babysit-merge-verify-escalation -->\nUnattended merge: held.") });
  await run(none);
  assert.deepEqual(none.writes(), []);
});

test("a pr-merge comment rewritten just before the label pairs with it", async () => {
  const w = world({ timeline: [commented(BOT, verifyBody(OLD), "2026-10-17T08:00:00Z", "2026-10-18T09:59:58Z"), labeled(BOT, "2026-10-18T10:00:00Z")] });
  await run(w);
  assert.equal(w.writes().at(-1)?.method, "DELETE");
});

test("a pr-merge risk comment created long ago and rewritten to escalate just before the label pairs with it", async () => {
  const escalatedRisk = `${riskBody(OLD)}\n\nThis refusal has stood unchanged at this head, so a person is needed: the pr-merge lane added the human-gated label.`;
  const w = world({ timeline: [commented(BOT, escalatedRisk, "2026-10-18T08:30:00Z", "2026-10-18T09:59:59Z"), labeled(BOT, "2026-10-18T10:00:00Z")] });
  await run(w);
  assert.equal(w.writes().length, 2);
  assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
  assert.deepEqual(w.writes()[1], { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("a pr-merge escalation posted as a new comment beside an older reasons comment pairs with the label", async () => {
  const line = "This refusal has stood unchanged at this head, so a person is needed: the pr-merge lane added the human-gated label.";
  const timeline = (head) => [
    commented(BOT, riskBody(head), "2026-10-18T08:30:00Z"),
    commented(BOT, `${riskBody(head)}\n\n${line}`, "2026-10-18T09:59:59Z"),
    labeled(BOT, "2026-10-18T10:00:00Z"),
  ];
  const moved = world({ timeline: timeline(OLD) });
  await run(moved);
  assert.equal(moved.writes().length, 2);
  assert.equal(moved.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
  const current = world({ timeline: timeline(HEAD) });
  await run(current);
  assert.deepEqual(current.writes(), []);
});

test("an old pr-merge comment with nothing written beside a later label is kept", async () => {
  const w = world({ timeline: [commented(BOT, riskBody(OLD), "2026-10-17T08:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a Dependabot-major escalation at an old head beside an older pr-merge comment comes off as head-moved", async () => {
  const major = `<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-dependabot-major -->\nUnattended merge: \`actions/checkout 5.0.0\` is a major version update at head \`${OLD}\`.`;
  for (const prior of [riskBody(OLD), verifyBody(OLD)]) {
    const w = world({
      timeline: [commented(BOT, prior, "2026-10-17T08:00:00Z"), commented(BOT, major, "2026-10-18T09:59:58Z"), labeled(BOT, "2026-10-18T10:00:00Z")],
    });
    await run(w);
    assert.equal(w.writes().length, 2, prior.split("\n")[0]);
  }
});

test("another lane's escalation just before the label keeps it beside an older pr-merge comment", async () => {
  const other = `<!-- work-items:escalation lane=pr-unblock kind=escalated -->\n<!-- pr-unblock resume-key=${KEY} -->\nThe pr-unblock lane stopped on this pull request and needs a person: why.`;
  const w = world({
    timeline: [commented(BOT, riskBody(OLD), "2026-10-17T08:00:00Z"), commented(BOT, other, "2026-10-18T09:59:58Z"), labeled(BOT, "2026-10-18T10:00:00Z")],
  });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a needs-human a person added beside a pr-merge escalation at an old head is kept", async () => {
  const w = world({ timeline: [commented(BOT, verifyBody(OLD), "2026-10-18T09:59:58Z"), labeled(OWNER, "2026-10-18T10:00:00Z")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a feedback-protected-path label comes off once the PR changes nothing under .github/workflows/, whatever else it changes under .github/", async () => {
  for (const [pullFiles, clears] of [
    [[{ filename: ".github/scripts/x.mjs" }, { filename: ".github/CODEOWNERS" }], true],
    [[{ filename: "README.md" }, { filename: ".github/workflows/ci.yml" }], false],
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("feedback-protected-path")], pullFiles });
    await run(w);
    assert.equal(w.writes().at(-1)?.method === "DELETE", clears, pullFiles[0].filename);
  }
});

const HOLD = "<!-- claude-lane-hold lane=claude-security-review sha=" + HEAD + " criteria=trust-gate -->";
const laneHold = (user, at, { footer = true, updatedAt = at } = {}) =>
  commented(user, `${HOLD}\nChanges a trust gate.${footer ? "\n\n`claude-lane: claude-security-review`\n" : ""}`, at, updatedAt);
const unlabeled = (actor, at) => ({ event: "unlabeled", actor, label: { name: "needs-human" }, created_at: at });

test("a review-lane hold keeps the label a clearing pr-unblock escalation would take off", async () => {
  for (const hold of [laneHold(ACTIONS_BOT, "2026-10-18T11:00:00Z"), laneHold(CLAUDE_BOT, "2026-10-18T11:00:00Z")]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), hold] });
    const { logs } = await run(w);
    assert.deepEqual(w.writes(), [], hold.user.login);
    assert.match(logs.join("\n"), /#7 kept: a review lane holds it/, hold.user.login);
  }
});

test("a review-lane hold written before the App's label, with no unlabel since, keeps it", async () => {
  const w = world({ timeline: [laneHold(ACTIONS_BOT, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a review-lane hold keeps a pr-merge head-moved escalation too", async () => {
  const w = world({ timeline: [...mergeEscalated(verifyBody(OLD)), laneHold(ACTIONS_BOT, "2026-10-18T11:00:00Z")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a review-lane hold a person approved by unlabeling no longer keeps a later escalation", async () => {
  const w = world({
    timeline: [
      laneHold(ACTIONS_BOT, "2026-10-18T08:00:00Z"),
      unlabeled(OWNER, "2026-10-18T09:00:00Z"),
      labeled(BOT, "2026-10-18T10:00:00Z"),
      escalated(),
    ],
  });
  await run(w, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.equal(w.writes().at(-1)?.method, "DELETE");
});

test("a review-lane hold an account off the trusted list unlabeled, or that the list does not read, keeps a later escalation", async () => {
  const timeline = [laneHold(ACTIONS_BOT, "2026-10-18T08:00:00Z"), unlabeled(STRANGER, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()];
  const w = world({ timeline });
  const { logs } = await run(w, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.some((line) => line.includes("a review lane holds it: <!-- claude-lane-hold")), logs.join("\n"));
  const unread = world({ timeline: timeline.map((item) => (item.event === "unlabeled" ? unlabeled(OWNER, item.created_at) : item)) });
  await run(unread, { TRUSTED_ACTORS_PATH: "/nonexistent/trusted-actors.json" });
  assert.deepEqual(unread.writes(), [], "no trusted list");
});

test("a review lane's labeled event is a hold until a trusted person unlabels it", async () => {
  const held = world({ timeline: [labeled(ACTIONS_BOT, "2026-10-18T08:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  const { logs } = await run(held, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.deepEqual(held.writes(), []);
  assert.ok(logs.some((line) => line.includes("a review lane holds it: needs-human added by github-actions[bot]")), logs.join("\n"));
  const lifted = world({ timeline: [labeled(ACTIONS_BOT, "2026-10-18T08:00:00Z"), unlabeled(OWNER, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  await run(lifted, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.equal(lifted.writes().at(-1)?.method, "DELETE");
});

test("a review-lane hold with no binding counts only unedited: an edit after posting makes it no lane's", async () => {
  const timeline = (updatedAt) => [
    laneHold(ACTIONS_BOT, "2026-10-18T08:00:00Z", { updatedAt }),
    unlabeled(OWNER, "2026-10-18T09:00:00Z"),
    labeled(BOT, "2026-10-18T10:00:00Z"),
    escalated(),
  ];
  const edited = world({ timeline: timeline("2026-10-18T09:30:00Z") });
  await run(edited);
  assert.equal(edited.writes().at(-1)?.method, "DELETE");
  const kept = world({ timeline: [laneHold(ACTIONS_BOT, "2026-10-18T11:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()] });
  await run(kept);
  assert.deepEqual(kept.writes(), []);
});

test("a hold marker from github-actions[bot] with no lane footer, or from another bot, is not a review-lane hold", async () => {
  for (const hold of [laneHold(ACTIONS_BOT, "2026-10-18T11:00:00Z", { footer: false }), laneHold(CODEX_BOT, "2026-10-18T11:00:00Z")]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), hold] });
    await run(w);
    assert.equal(w.writes().at(-1)?.method, "DELETE", hold.user.login);
  }
});

const signedHold = (user, at, updatedAt = at) =>
  commented(user, `${SIGNED_COMMITS_HOLD}\nLane commit check: these commits are not GitHub-verified, so no lane continues on this pull request until a human reviews them.\n\n- \`${KEY}\``, at, updatedAt);

test("check-signed-commits' marked comment keeps the label a clearing pr-unblock escalation would take off", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), signedHold(ACTIONS_BOT, "2026-10-18T11:00:00Z")] });
  const { logs } = await run(w);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.includes("clear-escalations: #7 kept: check-signed-commits holds it: a lane commit could not be verified"), logs.join("\n"));
});

test("check-signed-commits' marked comment keeps a pr-merge head-moved escalation too", async () => {
  const w = world({ timeline: [...mergeEscalated(verifyBody(OLD)), signedHold(ACTIONS_BOT, "2026-10-18T11:00:00Z")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("an unmarked bot comment, or the marker from another account, does not keep the label", async () => {
  for (const spoke of [
    commented(ACTIONS_BOT, "Lane commit check: these commits are not GitHub-verified.", "2026-10-18T11:00:00Z"),
    signedHold(CODEX_BOT, "2026-10-18T11:00:00Z"),
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), spoke] });
    await run(w);
    assert.equal(w.writes().at(-1)?.method, "DELETE", spoke.user.login);
  }
});

test("check-signed-commits' hold a person lifted by unlabeling no longer keeps a later escalation", async () => {
  const lifted = [signedHold(ACTIONS_BOT, "2026-10-18T08:00:00Z"), unlabeled(OWNER, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()];
  const w = world({ timeline: lifted });
  await run(w, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.equal(w.writes().at(-1)?.method, "DELETE");
  const edited = world({ timeline: [signedHold(ACTIONS_BOT, "2026-10-18T08:00:00Z", "2026-10-18T09:30:00Z"), ...lifted.slice(1)] });
  await run(edited);
  assert.deepEqual(edited.writes(), [], "edited after the unlabel");
});

const credentialHold = (user, at, updatedAt) => commented(user, `${CREDENTIAL_HOLD}\nReason: \`security\`\n\npr-verify withheld its fail at head \`${"a".repeat(40)}\`.`, at, updatedAt);

test("pr-verify's credential stop keeps the label a clearing escalation would take off, until a person lifts it", async () => {
  const held = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), credentialHold(ACTIONS_BOT, "2026-10-18T11:00:00Z")] });
  const { logs } = await run(held);
  assert.deepEqual(held.writes(), []);
  assert.ok(logs.includes("clear-escalations: #7 kept: pr-verify holds it for a credential, which a person lifts"), logs.join("\n"));
  const lifted = [credentialHold(ACTIONS_BOT, "2026-10-18T08:00:00Z"), unlabeled(OWNER, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()];
  const clear = world({ timeline: lifted });
  await run(clear, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.equal(clear.writes().at(-1)?.method, "DELETE", "a person lifted it");
  const forged = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), credentialHold(OWNER, "2026-10-18T11:00:00Z")] });
  const { logs: forgedLogs } = await run(forged, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.ok(!forgedLogs.some((line) => line.includes("for a credential")), "the marker from a person is not the hold");
});

const UNBOUND = "pr-merge's gate holds it on its risk score (evidence-unbound:claude-review: not bound: rerun-not-allowed)";
const SECURITY = "pr-merge's gate holds it on its risk score (security-finding: 1 open CRITICAL finding)";
const REPEATED = "pr-merge's gate refuses its verifier verdict (verify:repeated-fail)";
const TOO_OLD = "pr-merge's gate refuses its verifier verdict (verify:too-old)";
const UNTRUSTED = "pr-merge's lane does not take its issue link (untrusted-provenance)";
const UNTRUSTED_SPEC = "pr-merge's gate refuses its verifier verdict (verify:untrusted-spec)";
const COST = "pr-merge's gate holds it on its risk score (cost-review-required: infra/main.tf)";
const SPEC_CHANGED = "pr-merge's gate refuses its verifier verdict (verify:spec-changed)";
const NATIVE = { LANE_PRS: "native" };
const nativeEscalated = (reason, head = HEAD) => mergeEscalated(refusalBody(true, reason, head, "needs-human"));
const clean = (pull) => ({ head: pull.headRefOid, refusal: null, ineligible: null, reviews: null });
const refusing = (refusal) => (pull) => ({ head: pull.headRefOid, refusal, ineligible: null });
const risk = (codes) => `pr-merge's gate holds it on its risk score (${codes})`;
const reviewsNow = (reviews) => (pull) => ({ ...clean(pull), reviews });
const ineligible = (why) => (pull) => ({ head: pull.headRefOid, refusal: "verify:ineligible", ineligible: why });
const DELETE = { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined };

test("enable-auto-merge's label at the current head comes off once the gate's reader no longer refuses there", async () => {
  const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence: clean });
  const { code, logs } = await run(w, NATIVE);
  assert.equal(code, 0, logs.join("\n"));
  assert.deepEqual(w.reads, [{ pull: { number: 7, headRefOid: HEAD, baseRefOid: MAIN }, rung: "C3" }]);
  const [comment, removal] = w.writes();
  assert.equal(w.writes().length, 2);
  assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=refusal-cleared head=${HEAD} -->`);
  assert.match(comment.body.body, new RegExp(`\`${HEAD}\``));
  assert.deepEqual(removal, DELETE);
});

const handRefusal = (reasonLines, head = HEAD) =>
  [
    "<!-- work-items:escalation lane=pr-merge kind=escalated -->",
    "<!-- babysit-merge-risk -->",
    `Unattended merge: native auto-merge leaves this pull request unarmed at head \`${head}\`. A person must clear this reason, so the pr-merge lane added the \`needs-human\` label: fix the reason, then remove the label, and the next scheduled run judges it again.`,
    "",
    "```text",
    ...reasonLines,
    "```",
  ].join("\n");
const LONG_UNBOUND = `pr-merge's gate holds it on its risk score (evidence-unbound:${"a".repeat(37)}; files-incomplete)`;
const LONG_SECURITY = `pr-merge's gate holds it on its risk score (evidence-unbound:${"a".repeat(37)}; security-finding: 1 open CRITICAL finding)`;
const wrapAfterSemicolon = (reason) => [reason.slice(0, 99), `  ${reason.slice(100)}`];

test("enable-auto-merge's long refusal comes off in the old one-line format and the wrapped one", async () => {
  for (const body of [handRefusal([LONG_UNBOUND]), handRefusal(wrapAfterSemicolon(LONG_UNBOUND))]) {
    const w = world({ timeline: mergeEscalated(body), author: BOT, evidence: clean });
    const { logs } = await run(w, NATIVE);
    assert.deepEqual(w.writes().at(-1), DELETE, `${body}\n${logs.join("\n")}`);
  }
  for (const body of [handRefusal([LONG_SECURITY]), handRefusal(wrapAfterSemicolon(LONG_SECURITY))]) {
    const w = world({ timeline: mergeEscalated(body), author: BOT, evidence: clean });
    await run(w, NATIVE);
    assert.deepEqual(w.writes(), [], body);
  }
});

test("enable-auto-merge's label comes off when the reader now reads a refusal the lanes clear for the same cause", async () => {
  for (const [reason, evidence] of [
    [SPEC_CHANGED, refusing("verify:fail")],
    [SPEC_CHANGED, refusing("verify:earlier-fail")],
    [UNBOUND, (pull) => ({ ...clean(pull), reviews: "evidence-unbound:claude-review: not bound: rerun-allowed" })],
    [SPEC_CHANGED, reviewsNow("evidence-unbound:claude-review: not bound: rerun-allowed")],
    [REPEATED, refusing("verify:repeated-fail")],
    [TOO_OLD, refusing("verify:too-old")],
  ]) {
    const w = world({ timeline: nativeEscalated(reason), author: BOT, evidence });
    await run(w, NATIVE);
    assert.deepEqual(w.writes().at(-1), DELETE, `${reason} ${evidence}`);
  }
});

const PERSON_CLASS = [
  SECURITY,
  risk("trust-gate:trusted-actors: widens the trusted actors"),
  COST,
  risk("high-path:**: a symlink"),
  risk("high-path:.github/workflows/**: .github/workflows/ci.yml"),
  UNTRUSTED_SPEC,
  UNTRUSTED,
  "pr-merge's lane does not take its issue link (unreadable: timed out)",
  "pr-merge's gate refuses its verifier verdict (verify:ineligible)",
  risk("a-new-code: x"),
  risk("files-incomplete-x: d"),
  "pr-merge's gate refuses its verifier verdict (verify:fail-x)",
  risk("evidence-unbound:claude-review: not bound: x; security-finding: 1 open"),
];

test("a person-class label is never removed at its head, even when nothing refuses", async () => {
  for (const reason of PERSON_CLASS) {
    for (const evidence of [clean, reviewsNow("evidence-unbound:claude-review: not bound: rerun-allowed"), refusing("verify:fail")]) {
      const w = world({ timeline: nativeEscalated(reason), author: BOT, evidence });
      const { code, logs } = await run(w, NATIVE);
      assert.equal(code, 0, `${reason}\n${logs.join("\n")}`);
      assert.deepEqual(w.reads, [], reason);
      assert.deepEqual(w.writes(), [], reason);
      assert.match(logs.join("\n"), /one a person clears/, reason);
    }
  }
});

test("a lane-class label comes off at its head once nothing refuses", async () => {
  for (const reason of [
    SPEC_CHANGED,
    "pr-merge's gate refuses its verifier verdict (verify:fail)",
    "pr-merge's gate refuses its verifier verdict (verify:earlier-fail)",
    UNBOUND,
    risk("files-incomplete: the changed-file listing did not read whole"),
    risk("manifest-review-required: plugins/x/.claude-plugin/plugin.json"),
  ]) {
    const w = world({ timeline: nativeEscalated(reason), author: BOT, evidence: clean });
    const { code, logs } = await run(w, NATIVE);
    assert.equal(code, 0, logs.join("\n"));
    assert.equal(w.reads.length, 1, reason);
    assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=refusal-cleared head=${HEAD} -->`, reason);
    assert.deepEqual(w.writes()[1], DELETE, reason);
  }
});

test("a lane-class label stays when the reader's answer no longer shows its cause", async () => {
  for (const [reason, evidence] of [
    [SPEC_CHANGED, refusing("verify:unreadable")],
    [SPEC_CHANGED, refusing("verify:missing")],
    [UNBOUND, reviewsNow("unreadable: no agent identity")],
    [SPEC_CHANGED, reviewsNow("unreadable: no agent identity")],
    [UNBOUND, refusing("verify:fail")],
    [SPEC_CHANGED, ineligible("not-agent-ready")],
    [risk("files-incomplete: the listing did not read whole"), reviewsNow("high-path:infra/**: infra/main.tf")],
    [UNBOUND, reviewsNow("security-finding: 1 open CRITICAL finding")],
    [SPEC_CHANGED, refusing("verify:untrusted-spec")],
  ]) {
    const w = world({ timeline: nativeEscalated(reason), author: BOT, evidence });
    await run(w, NATIVE);
    assert.equal(w.reads.length, 1, `${reason} ${evidence}`);
    assert.deepEqual(w.writes(), [], `${reason} ${evidence}`);
  }
});

test("enable-auto-merge's label stays while its cause, or another a person must clear, holds at the head", async () => {
  for (const evidence of [
    (pull) => ({ ...clean(pull), reviews: "security-finding: 1 open CRITICAL finding" }),
    (pull) => ({ ...clean(pull), reviews: "trust-gate:trusted-actors: widens the trusted actors" }),
    refusing("verify:untrusted-spec"),
    ineligible("untrusted-provenance"),
    () => null,
    () => ({ ...clean({ headRefOid: OLD }) }),
    () => {
      throw new Error("babysit_verify_evidence.py exited 1");
    },
  ]) {
    const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence });
    const { code, logs } = await run(w, NATIVE);
    assert.equal(code, 0, `${evidence}\n${logs.join("\n")}`);
    assert.deepEqual(w.writes(), [], String(evidence));
  }
});

test("enable-auto-merge's hold-path or cost-path label is never judged on the reader's answer", async () => {
  for (const reason of ["it changes .github/workflows/ci.yml, a hold path", "it changes infra/main.ts, a cost path"]) {
    const w = world({ timeline: nativeEscalated(reason), author: BOT, evidence: clean });
    await run(w, NATIVE);
    assert.deepEqual(w.writes(), [], reason);
    assert.deepEqual(w.reads, [], reason);
  }
});

test("a label a person added, or added back, beside enable-auto-merge's comment is kept unread", async () => {
  for (const timeline of [
    [commented(BOT, refusalBody(true, UNBOUND, HEAD, "needs-human"), "2026-10-18T09:59:58Z"), labeled(OWNER, "2026-10-18T10:00:00Z")],
    [...nativeEscalated(UNBOUND), unlabeled(OWNER, "2026-10-18T11:00:00Z"), labeled(OWNER, "2026-10-18T11:00:10Z")],
  ]) {
    const w = world({ timeline, author: BOT, evidence: clean });
    await run(w, NATIVE);
    assert.deepEqual(w.writes(), []);
    assert.deepEqual(w.reads, []);
  }
});

test("a pr-merge person comment not in enable-auto-merge's exact shape, or edited since, is not re-judged", async () => {
  const body = refusalBody(true, UNBOUND, HEAD, "needs-human");
  for (const timeline of [
    mergeEscalated(`${body}\nedited`),
    [commented(BOT, body, "2026-10-18T09:00:00Z", "2026-10-18T09:59:58Z"), labeled(BOT, "2026-10-18T10:00:00Z")],
  ]) {
    const w = world({ timeline, author: BOT, evidence: clean });
    await run(w, NATIVE);
    assert.deepEqual(w.writes(), []);
    assert.deepEqual(w.reads, []);
  }
});

test("enable-auto-merge's refusal at an old head comes off as head-moved without a read", async () => {
  const w = world({ timeline: nativeEscalated(SECURITY, OLD), author: BOT, evidence: clean });
  await run(w, NATIVE);
  assert.deepEqual(w.reads, []);
  assert.equal(w.writes()[0].body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=head-moved head=${HEAD} -->`);
  assert.deepEqual(w.writes()[1], DELETE);
});

test("enable-auto-merge's comment on a pull request a person opened is not read", async () => {
  const w = world({ timeline: nativeEscalated(UNBOUND), author: OWNER, evidence: clean });
  await run(w, NATIVE);
  assert.deepEqual(w.reads, []);
  assert.deepEqual(w.writes(), []);
});

test("enable-auto-merge's comment beside another pr-merge escalation is not read", async () => {
  for (const other of [verifyBody(HEAD), sharedCopyBody(HEAD)]) {
    const timeline = [commented(BOT, other, "2026-10-18T09:59:50Z"), ...nativeEscalated(UNBOUND)];
    const w = world({ timeline, author: BOT, evidence: clean });
    await run(w, NATIVE);
    assert.deepEqual(w.reads, [], other);
    assert.deepEqual(w.writes(), [], other);
  }
});

test("another pr-merge escalation alone at the head is not read as enable-auto-merge's", async () => {
  for (const other of [verifyBody(HEAD), sharedCopyBody(HEAD)]) {
    const w = world({ timeline: mergeEscalated(other), author: BOT, evidence: clean });
    const { code, logs } = await run(w, NATIVE);
    assert.equal(code, 0, logs.join("\n"));
    assert.deepEqual(w.reads, [], other);
    assert.deepEqual(w.writes(), [], other);
  }
});

test("enable-auto-merge's comment is not read under merge.lane-prs gate", async () => {
  for (const env of [{ LANE_PRS: "gate" }, {}]) {
    const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence: clean });
    await run(w, env);
    assert.deepEqual(w.reads, [], JSON.stringify(env));
    assert.deepEqual(w.writes(), [], JSON.stringify(env));
  }
});

test("a label enable-auto-merge put back after this script cleared it is judged again", async () => {
  const timeline = [
    ...nativeEscalated(UNBOUND),
    commented(BOT, `<!-- pr-pipeline needs-human-cleared reason=refusal-cleared head=${HEAD} -->\ncleared`, "2026-10-18T11:00:00Z"),
    unlabeled(BOT, "2026-10-18T11:00:01Z"),
    labeled(BOT, "2026-10-18T12:00:00Z"),
  ];
  const kept = world({ timeline, author: BOT, evidence: (pull) => ({ ...clean(pull), reviews: "security-finding: 1 open CRITICAL finding" }) });
  await run(kept, NATIVE);
  assert.equal(kept.reads.length, 1);
  assert.deepEqual(kept.writes(), []);
  const gone = world({ timeline, author: BOT, evidence: clean });
  await run(gone, NATIVE);
  assert.equal(gone.writes().length, 2);
  assert.deepEqual(gone.writes()[1], DELETE);
});

test("at most NATIVE_READS_PER_RUN reader runs a run", async () => {
  const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence: () => null });
  const held = Array.from({ length: NATIVE_READS_PER_RUN + 2 }, (_, i) => ({ number: 7, pull_request: {}, i }));
  const github = async (method, path, body) => (method === "GET" && path.includes("issues?state=open") ? (path.endsWith("page=1") ? held : []) : w.github(method, path, body));
  const { logs } = await run({ ...w, github }, NATIVE);
  assert.equal(w.reads.length, NATIVE_READS_PER_RUN);
  assert.equal(logs.filter((line) => /reader runs this run/.test(line)).length, 2);
});

test("labels past the read cap are read on a later run", async () => {
  const numbers = Array.from({ length: NATIVE_READS_PER_RUN + 1 }, (_, i) => 7 + i);
  const read = new Set();
  for (let runNumber = 1; runNumber <= numbers.length; runNumber += 1) {
    const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence: reviewsNow("unreadable: no agent identity"), numbers });
    await run(w, { ...NATIVE, GITHUB_RUN_NUMBER: String(runNumber) });
    assert.equal(w.reads.length, NATIVE_READS_PER_RUN);
    for (const { pull } of w.reads) {
      read.add(pull.number);
    }
  }
  assert.deepEqual([...read].sort((a, b) => a - b), numbers);
});

import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const PERSON_ID = 153232337;
const APP_ID = 337595936;
const STRANGER = { login: "drive-by", id: 99, type: "User" };
const PERSON = { login: "kyle-sexton", id: PERSON_ID, type: "User" };
const APP_ACTOR = { login: BOT.login, id: APP_ID, type: "Bot" };
const MAIN_THEN = "d".repeat(40);
const TRUSTED_DIR = mkdtempSync(join(tmpdir(), "clear-escalations-"));
after(() => rmSync(TRUSTED_DIR, { recursive: true, force: true }));
const TRUSTED = join(TRUSTED_DIR, "trusted-actors.json");
writeFileSync(
  TRUSTED,
  JSON.stringify({
    version: 1,
    actors: [
      { id: PERSON_ID, login: "kyle-sexton", kind: "human" },
      { id: APP_ID, login: BOT.login, kind: "bot" },
      { id: 209825114, login: "claude[bot]", kind: "bot" },
    ],
  }),
);
const TRUST_ENV = { TRUSTED_ACTORS_PATH: TRUSTED, BABYSIT_VERIFY_GH_TOKEN: "job-token" };

const activityOf = (pushes) => [
  ...pushes.map(({ actor, after, at }) => ({ activity_type: "push", actor, after, before: KEY, timestamp: at })).reverse(),
  { activity_type: "branch_creation", actor: PERSON, after: KEY, before: "0".repeat(40), timestamp: "2026-10-17T09:00:00Z" },
];
const pushedBy = (actor, after = HEAD, at = "2026-10-18T11:00:00Z") => ({ actor, after, at });
const run_ = (name, conclusion, id, status = "completed") => ({ id, name, status, conclusion, app: { slug: "github-actions" } });
const GREEN = [run_("ci-status", "failure", 1), run_("test-node", "success", 2), run_("lint-repo", "skipped", 3)];

const ACTIVITY = `/repos/${REPO}/activity?ref=${encodeURIComponent("refs/heads/feat/x")}&direction=desc&per_page=100`;

function readerFor({ pushes = [pushedBy(PERSON)], contains = true, checkRuns = GREEN, calls = [] } = {}) {
  return async (method, path) => {
    calls.push(path);
    if (method !== "GET") {
      throw new Error(`the reader writes nothing: ${method} ${path}`);
    }
    if (path === ACTIVITY) {
      return activityOf(pushes);
    }
    if (path === `/repos/${REPO}/commits?sha=main&until=${encodeURIComponent("2026-10-18T10:00:05.000Z")}&per_page=1`) {
      return [{ sha: MAIN_THEN }];
    }
    if (path === `/repos/${REPO}/compare/${MAIN_THEN}...${HEAD}`) {
      return contains ? { status: "ahead", behind_by: 0 } : { status: "diverged", behind_by: 3 };
    }
    if (path.startsWith(`/repos/${REPO}/commits/${HEAD}/check-runs?filter=all&per_page=100&page=`)) {
      return { check_runs: path.endsWith("page=1") ? checkRuns : [] };
    }
    throw new Error(`unexpected reader ${method} ${path}`);
  };
}

const WORKFLOW_MAIN = [{ filename: ".github/workflows/pr-merge.yml" }];
const stagedTimeline = () => [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("workflow-staged")];

test("workflow-staged comes off once a trusted person moved the head past the resume key with main merged in, though main still changes workflows", async () => {
  const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor() });
  await run(w, TRUST_ENV);
  const [comment, removal] = w.writes();
  assert.equal(w.writes().length, 2);
  assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=workflow-staged head=${HEAD} -->`);
  assert.match(comment.body.body, /kyle-sexton/);
  assert.match(comment.body.body, new RegExp(MAIN_THEN));
  assert.equal(removal.method, "DELETE");
});

test("a lanes App push is not a trusted move: the App never lifts its own stop with its own push", async () => {
  for (const pushes of [[pushedBy(APP_ACTOR)], [pushedBy(PERSON, "e".repeat(40), "2026-10-18T10:30:00Z"), pushedBy(APP_ACTOR)]]) {
    for (const reason of ["workflow-staged", "ci-fix-escalated"]) {
      const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(reason)], mainFiles: WORKFLOW_MAIN, reader: readerFor({ pushes }) });
      await run(w, TRUST_ENV);
      assert.deepEqual(w.writes(), [], `${reason} ${JSON.stringify(pushes)}`);
    }
  }
});

const REVIEW_FILES = { "claude-review": "pr-review-hosted.yml", "claude-security-review": "pr-review-security-hosted.yml" };
const STATUS_JOBS = { "claude-review": "PR Review / review-status", "claude-security-review": "PR Review Security / review-status" };
const PRE_RENAME_STATUS_JOBS = { "claude-review": "pr-review / review-status", "claude-security-review": "pr-review-security / review-status" };
const TITLE_STATUS_JOBS = { "claude-review": "PR Review / Status", "claude-security-review": "PR Review Security / Status" };
const TITLE_ID_STATUS_JOBS = { "claude-review": "pr-review / Status", "claude-security-review": "pr-review-security / Status" };
const PLANNED_STATUS_JOBS = { "claude-review": "PR Review / Publish Review", "claude-security-review": "PR Review Security / Publish Review" };
const PLANNED_ID_STATUS_JOBS = { "claude-review": "pr-review / Publish Review", "claude-security-review": "pr-review-security / Publish Review" };
const RETIRED_STATUS_JOBS = { "claude-review": "pr-review / claude-review-status", "claude-security-review": "pr-review-security / security-review" };
function laneReader({ pushes = [pushedBy(APP_ACTOR)], scopes = { "claude-review": "incremental since=" + KEY, "claude-security-review": "whole" }, runStatus = "completed", jobs = STATUS_JOBS } = {}) {
  const fallback = readerFor({ pushes });
  return async (method, path) => {
    for (const [index, [lane, file]] of Object.entries(REVIEW_FILES).entries()) {
      const job = jobs[lane];
      const runId = 800 + index;
      const jobId = 900 + index;
      if (path === `/repos/${REPO}/actions/workflows/${file}/runs?head_sha=${HEAD}&event=pull_request&per_page=100`) {
        const runs = lane in scopes ? [{ id: runId, path: `.github/workflows/${file}`, head_sha: HEAD, event: "pull_request", head_repository: { full_name: REPO }, status: runStatus, conclusion: runStatus === "completed" ? "success" : null }] : [];
        return { workflow_runs: runs };
      }
      if (path === `/repos/${REPO}/actions/runs/${runId}/jobs?filter=latest&per_page=100`) {
        return { jobs: [{ id: jobId, name: job, status: "completed", conclusion: "success" }] };
      }
      if (path === `/repos/${REPO}/check-runs/${jobId}/annotations?per_page=100`) {
        return [{ title: "claude-lane-review-complete", annotation_level: "notice", message: `claude-lane-review-complete lane=${lane} sha=${HEAD} findings=1 inline=1 scope=${scopes[lane]}` }];
      }
    }
    return fallback(method, path);
  };
}
const securitySummary = (critical = 0, head = HEAD) =>
  commented(ACTIONS_BOT, `<!-- claude-lane-reviewed-head lane=claude-security-review sha=${head} -->\nSummary.\n\ncritical-findings: ${critical}\n\nclaude-lane: claude-security-review`, "2026-10-18T11:30:00Z");
const notLandedTimeline = (summary = securitySummary()) => [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded(), summary];
const REVIEWER_AUTHOR = { __typename: "Bot", login: "github-actions" };
const severityThread = (severity) => ({ ...reviewThread(false, [REVIEWER_AUTHOR]), opening: { nodes: [{ body: `Finding.\n\n${severity}\n\nclaude-lane: claude-security-review` }] } });
const WAITING = `a push no trusted person made moved the head; waiting for clean review lanes at ${HEAD}`;

test("feedback-not-landed comes off after a lanes App push once both review lanes read the new head clean, an open SUGGESTION or IMPORTANT thread included", async () => {
  for (const [severity, jobs] of [
    ["severity: SUGGESTION", STATUS_JOBS],
    ["severity: IMPORTANT", STATUS_JOBS],
    ["severity: SUGGESTION", PRE_RENAME_STATUS_JOBS],
    ["severity: SUGGESTION", TITLE_STATUS_JOBS],
    ["severity: SUGGESTION", TITLE_ID_STATUS_JOBS],
    ["severity: SUGGESTION", PLANNED_STATUS_JOBS],
    ["severity: SUGGESTION", PLANNED_ID_STATUS_JOBS],
  ]) {
    const label = `${severity} ${jobs["claude-review"]}`;
    const w = world({ timeline: notLandedTimeline(), reader: laneReader({ jobs }), reviewThreads: () => threadPage([reviewThread(true, [LANE_AUTHOR]), severityThread(severity)]) });
    const { code } = await run(w, TRUST_ENV);
    assert.equal(code, 0, label);
    const [comment, removal] = w.writes();
    assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=feedback-not-landed head=${HEAD} -->`, label);
    assert.match(comment.body.body, /both review lanes completed a review of it/);
    assert.deepEqual(removal, { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined }, label);
  }
});

test("feedback-not-landed stays after a lanes App push while the review lanes have not reviewed the new head", async () => {
  for (const [label, reader, timeline] of [
    ["no lane run", laneReader({ scopes: {} }), notLandedTimeline()],
    ["only one lane ran", laneReader({ scopes: { "claude-security-review": "whole" } }), notLandedTimeline()],
    ["runs still in progress", laneReader({ runStatus: "in_progress" }), notLandedTimeline()],
    ["a status job under another caller job", laneReader({ jobs: { ...STATUS_JOBS, "claude-review": "other / review-status" } }), notLandedTimeline()],
    ["the other lane's status job name", laneReader({ jobs: { ...STATUS_JOBS, "claude-security-review": "PR Review / review-status" } }), notLandedTimeline()],
    ["the other lane's Title Case status job name", laneReader({ jobs: { ...STATUS_JOBS, "claude-security-review": "PR Review / Status" } }), notLandedTimeline()],
    ["the Title Case status job under another caller job", laneReader({ jobs: { ...STATUS_JOBS, "claude-review": "other / Status" } }), notLandedTimeline()],
    ["the other lane's planned status job name", laneReader({ jobs: { ...STATUS_JOBS, "claude-security-review": "PR Review / Publish Review" } }), notLandedTimeline()],
    ["the planned status job under another caller job", laneReader({ jobs: { ...STATUS_JOBS, "claude-review": "other / Publish Review" } }), notLandedTimeline()],
    ["pr-review.yml's Title Case job", laneReader({ jobs: { ...STATUS_JOBS, "claude-review": "pr-review / Claude" } }), notLandedTimeline()],
    ["the review status job's retired name", laneReader({ jobs: { ...STATUS_JOBS, "claude-review": RETIRED_STATUS_JOBS["claude-review"] } }), notLandedTimeline()],
    ["the security status job's retired name", laneReader({ jobs: { ...STATUS_JOBS, "claude-security-review": RETIRED_STATUS_JOBS["claude-security-review"] } }), notLandedTimeline()],
    ["an incremental security review", laneReader({ scopes: { "claude-review": "whole", "claude-security-review": `incremental since=${KEY}` } }), notLandedTimeline()],
    ["no security summary", laneReader(), notLandedTimeline(commented(ACTIONS_BOT, "CI summary.", "2026-10-18T11:30:00Z"))],
    ["a summary of an earlier head", laneReader(), notLandedTimeline(securitySummary(0, KEY))],
    ["no job token", undefined, notLandedTimeline()],
  ]) {
    const w = world({ timeline, reader });
    const { logs } = await run(w, reader === undefined ? { TRUSTED_ACTORS_PATH: TRUSTED } : TRUST_ENV);
    assert.deepEqual(w.writes(), [], label);
    assert.ok(logs.some((line) => line.includes(WAITING)), `${label}: ${logs.join("\n")}`);
  }
});

test("feedback-not-landed stays after a lanes App push while an unresolved review thread carries a CRITICAL or unreadable severity", async () => {
  for (const severity of ["severity: CRITICAL", "", "severity: SUGGESTION\nseverity: IMPORTANT"]) {
    const w = world({ timeline: notLandedTimeline(), reader: laneReader(), reviewThreads: () => threadPage([severityThread(severity)]) });
    const { logs } = await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], severity);
    assert.ok(logs.some((line) => line.includes(WAITING)), severity);
  }
});

test("feedback-not-landed stays after a lanes App push when the security review reports a CRITICAL finding", async () => {
  for (const timeline of [notLandedTimeline(securitySummary(1)), notLandedTimeline({ ...securitySummary(0), updated_at: "2026-10-18T12:00:00Z" })]) {
    const w = world({ timeline, reader: laneReader() });
    const { logs } = await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), []);
    assert.ok(logs.some((line) => line.includes(WAITING)), logs.join("\n"));
  }
});

test("feedback-not-landed comes off after a trusted person's push, as before, with no review lane read", async () => {
  const calls = [];
  const w = world({
    timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded()],
    reader: readerFor({ calls }),
    reviewThreads: () => threadPage([reviewThread(true, [PERSON_AUTHOR, LANE_AUTHOR]), reviewThread(false, [PERSON_AUTHOR])]),
  });
  const { code } = await run(w, TRUST_ENV);
  assert.equal(code, 0);
  const [comment, removal] = w.writes();
  assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=feedback-not-landed head=${HEAD} -->`);
  assert.match(comment.body.body, /kyle-sexton moved the head/);
  assert.match(comment.body.body, /no review thread the lane replied to is unresolved/);
  assert.equal(removal.method, "DELETE");
  assert.ok(!calls.some((path) => path.includes("/actions/")), calls.join("\n"));
});

test("feedback-not-landed stays after a lanes App push when another escalation is recorded against the label", async () => {
  for (const [label, earlier, named] of [
    ["a pr-merge risk hold", commented(BOT, riskBody(OLD), "2026-10-18T09:00:00Z"), "<!-- babysit-merge-risk -->"],
    ["a security escalation", escalated("feedback-question-security", { at: "2026-10-18T09:00:00Z" }), "feedback-question-security"],
    ["an unknown reason", escalated("some-future-reason", { at: "2026-10-18T09:00:00Z" }), "some-future-reason"],
  ]) {
    const w = world({ timeline: [earlier, ...notLandedTimeline()], reader: laneReader() });
    const { logs } = await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], label);
    assert.ok(logs.some((line) => line.includes("feedback-not-landed still holds") && line.includes(`${named} is recorded against the label`)), `${label}: ${logs.join("\n")}`);
  }
});

test("feedback-not-landed comes off after a lanes App push when another escalation came before a person removed the label", async () => {
  const lifted = [commented(BOT, riskBody(OLD), "2026-10-18T08:00:00Z"), { event: "unlabeled", actor: OWNER, label: { name: "needs-human" }, created_at: "2026-10-18T09:00:00Z" }];
  const w = world({ timeline: [...lifted, ...notLandedTimeline()], reader: laneReader() });
  await run(w, TRUST_ENV);
  assert.deepEqual(w.writes().at(-1), { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("workflow-staged stays when any push since the label is by an account off the trusted list", async () => {
  for (const pushes of [
    [pushedBy(STRANGER)],
    [pushedBy(STRANGER, "e".repeat(40), "2026-10-18T10:30:00Z"), pushedBy(PERSON)],
    [pushedBy({ login: "claude[bot]", id: 209825114, type: "Bot" })],
    [pushedBy({ login: BOT.login, id: 1, type: "Bot" })],
  ]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor({ pushes }) });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], JSON.stringify(pushes));
  }
});

test("with merge.escalation-trusted-push false, a push by one of our own actors off the human list (the lanes App, a listed bot) moves the head, and the run logs each pusher", async () => {
  for (const [pushes, logins] of [
    [[pushedBy(APP_ACTOR)], BOT.login],
    [[pushedBy({ login: BOT.login, id: 1, type: "Bot" })], BOT.login],
    [[pushedBy({ login: "claude[bot]", id: 209825114, type: "Bot" })], "claude[bot]"],
  ]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor({ pushes }) });
    const { logs } = await run(w, { ...TRUST_ENV, ...switchesOff() });
    assert.equal(w.writes().length, 2, JSON.stringify(pushes));
    assert.equal(w.writes()[1].method, "DELETE");
    assert.ok(logs.includes(`clear-escalations: #7 ${logins} is one of our actors but not a listed human, and merge.escalation-trusted-push is off, so that push counts`), logs.join("\n"));
  }
});

test("with merge.escalation-trusted-push false, a push by an account that is not one of our actors still keeps the label", async () => {
  for (const pushes of [[pushedBy(STRANGER)], [pushedBy(STRANGER, "e".repeat(40), "2026-10-18T10:30:00Z"), pushedBy(APP_ACTOR)]]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor({ pushes }) });
    await run(w, { ...TRUST_ENV, ...switchesOff() });
    assert.deepEqual(w.writes(), [], JSON.stringify(pushes));
  }
});

test("with merge.escalation-trusted-push false and a trusted-actor list that does not read, even the lanes App's push keeps the label", async () => {
  const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor({ pushes: [pushedBy(APP_ACTOR)] }) });
  await run(w, { ...TRUST_ENV, TRUSTED_ACTORS_PATH: join(TRUSTED_DIR, "absent.json"), ...switchesOff() });
  assert.deepEqual(w.writes(), []);
});

test("workflow-staged stays when the head does not contain main as it was at the escalation", async () => {
  const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor({ contains: false }) });
  await run(w, TRUST_ENV);
  assert.deepEqual(w.writes(), []);
});

test("workflow-staged stays when the newest push is not the head, or no push since the label is read", async () => {
  for (const pushes of [[pushedBy(PERSON, "e".repeat(40))], []]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: readerFor({ pushes }) });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), []);
  }
});

test("workflow-staged stays when the activity page does not reach back to the label", async () => {
  const pushes = Array.from({ length: 100 }, (_, index) => pushedBy(PERSON, index === 99 ? HEAD : "e".repeat(40), new Date(Date.parse("2026-10-18T11:00:00Z") + index * 60_000).toISOString()));
  const reader = async (method, path) =>
    path.includes("/activity?") ? pushes.map(({ actor, after, at }) => ({ activity_type: "push", actor, after, timestamp: at })) : readerFor()(method, path);
  const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader });
  await run(w, TRUST_ENV);
  assert.deepEqual(w.writes(), []);
});

const pagedReader = (rows, link = (n, pages) => n + 1 < pages.length) => {
  const pages = Array.from({ length: Math.max(1, Math.ceil(rows.length / 100)) }, (_, n) => rows.slice(n * 100, n * 100 + 100));
  return async (method, path) => {
    if (!path.startsWith(ACTIVITY)) {
      return readerFor()(method, path);
    }
    const n = Number(/&after=c(\d+)$/.exec(path)?.[1] ?? 0);
    const page = [...(pages[n] ?? [])];
    return Object.defineProperty(page, Symbol.for("github.link"), { value: link(n, pages) ? `<https://api.github.com/repositories/1/activity?after=c${n + 1}>; rel="next"` : null });
  };
};
const longHistory = (count) => activityOf(Array.from({ length: count }, (_, i) => pushedBy(PERSON, i === count - 1 ? HEAD : "e".repeat(40), new Date(Date.parse("2026-10-18T11:00:00Z") + i * 1000).toISOString())));

test("workflow-staged comes off when the trusted move reads past the first activity page, or ends on an empty one", async () => {
  for (const [label, reader] of [
    ["the branch creation on page 2", pagedReader(longHistory(100))],
    ["an empty page after a full one", pagedReader(longHistory(99), (n) => n === 0)],
  ]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader });
    await run(w, TRUST_ENV);
    assert.equal(w.writes().at(-1)?.method, "DELETE", label);
  }
});

test("workflow-staged stays at the activity cursor's end: a full page with no next link, or more than 20 pages", async () => {
  for (const [label, reader] of [
    ["no next link", pagedReader(longHistory(100), () => false)],
    ["past 20 pages", pagedReader(longHistory(2000))],
  ]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], label);
  }
});

test("workflow-staged stays when a later activity page fails to read or is not a list", async () => {
  const pages = pagedReader(longHistory(99), (n) => n === 0);
  for (const [label, page2] of [
    ["page 2 throws", () => Promise.reject(new Error("GET activity returned 500"))],
    ["page 2 is not a list", async () => ({ message: "Not Found" })],
  ]) {
    const reader = (method, path) => (path.startsWith(ACTIVITY) && path.endsWith("&after=c1") ? page2() : pages(method, path));
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], label);
  }
});

test("workflow-staged stays at the resume key, on a fork head, and without the trusted list or the job token", async () => {
  const atKey = world({
    timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), commented(BOT, escalationBody("workflow-staged").replaceAll(KEY, HEAD), "2026-10-18T10:00:05Z")],
    mainFiles: WORKFLOW_MAIN,
    reader: readerFor(),
  });
  await run(atKey, TRUST_ENV);
  assert.deepEqual(atKey.writes(), []);
  const fork = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, headRepo: "someone/fork", reader: readerFor() });
  await run(fork, TRUST_ENV);
  assert.deepEqual(fork.writes(), []);
  for (const env of [{ BABYSIT_VERIFY_GH_TOKEN: "job-token", TRUSTED_ACTORS_PATH: "/nonexistent/trusted-actors.json" }, { TRUSTED_ACTORS_PATH: TRUSTED }]) {
    const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader: env.BABYSIT_VERIFY_GH_TOKEN ? readerFor() : undefined });
    await run(w, env);
    assert.deepEqual(w.writes(), []);
  }
});

test("an unreadable job-token read keeps the label without failing the run", async () => {
  const reader = async () => {
    throw new Error("HTTP 502");
  };
  const w = world({ timeline: stagedTimeline(), mainFiles: WORKFLOW_MAIN, reader });
  const { code } = await run(w, TRUST_ENV);
  assert.equal(code, 0);
  assert.deepEqual(w.writes(), []);
});

const CI_FIX = ["ci-fix-round-cap", "ci-fix-empty", "ci-fix-invalid", "ci-fix-not-applied", "ci-fix-escalated"];

test("a ci-fix stop comes off once a trusted push moved the head and no check but ci-status fails there", async () => {
  for (const reason of CI_FIX) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(reason)], headChecks: GREEN, reader: readerFor() });
    await run(w, TRUST_ENV);
    assert.equal(w.writes().length, 2, reason);
    assert.match(w.writes()[0].body.body, new RegExp(`reason=${reason} head=${HEAD}`));
    assert.match(w.writes()[0].body.body, /no check other than CI Status fails/);
  }
});

test("a ci-fix stop stays while a check fails, runs, or none has passed at the head, or the head never moved", async () => {
  for (const checkRuns of [
    [...GREEN, run_("test-bash (0)", "failure", 4)],
    [...GREEN, run_("test-bash (0)", null, 4, "in_progress")],
    [...GREEN, run_("test-python", "cancelled", 4)],
    [run_("test-node", "failure", 2), run_("test-node", "skipped", 9)],
    [run_("ci-status", "failure", 1), run_("lint-repo", "skipped", 3)],
    [...GREEN, run_("deploy", "action_required", 4)],
    [...GREEN, run_("test-go", "stale", 4)],
    [...GREEN, run_("test-go", null, 4)],
    [],
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")], headChecks: checkRuns, reader: readerFor({ checkRuns }) });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], JSON.stringify(checkRuns));
  }
  const unmoved = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")], headChecks: GREEN, reader: readerFor({ pushes: [pushedBy(STRANGER)] }) });
  await run(unmoved, TRUST_ENV);
  assert.deepEqual(unmoved.writes(), []);
});

test("a ci-fix stop passes with a neutral check at the head", async () => {
  const neutral = [...GREEN, run_("pr-unblock / publish-feedback", "neutral", 4)];
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")], headChecks: neutral, reader: readerFor({ checkRuns: neutral }) });
  await run(w, TRUST_ENV);
  assert.equal(w.writes().at(-1)?.method, "DELETE");
});

const CHECK_RUNS_AT_HEAD = `/repos/${REPO}/commits/${HEAD}/check-runs?`;
const REQUIRED_RUNS_AT_HEAD = `/repos/${REPO}/actions/workflows/pr-require-checks.yml/runs?head_sha=${HEAD}&`;

test("a ci-fix stop reads the head's check runs once a run, whichever check judges it, and its verdict holds", async () => {
  const unreadReader = (calls) => {
    const inner = readerFor({ calls });
    return async (method, path) => {
      if (path.startsWith(CHECK_RUNS_AT_HEAD)) {
        calls.push(path);
        throw new Error("HTTP 502");
      }
      return inner(method, path);
    };
  };
  for (const [label, headChecks, cleared, readerOf = (calls) => readerFor({ calls, checkRuns: headChecks })] of [
    ["failing", RED, true],
    ["cancelled", [check("test-node", "cancelled")], true],
    ["passing", GREEN, true],
    ["unread", new Error("HTTP 502"), false, unreadReader],
  ]) {
    const readerCalls = [];
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")], headChecks, reader: readerOf(readerCalls) });
    const { code } = await run(w, TRUST_ENV);
    assert.equal(code, 0, label);
    assert.equal(w.writes().at(-1)?.method === "DELETE", cleared, `${label}: cleared`);
    const paths = [...w.calls.map((call) => call.path), ...readerCalls];
    const checkRunReads = paths.filter((path) => path.startsWith(CHECK_RUNS_AT_HEAD)).length;
    const requiredReads = label === "unread" ? 0 : 1;
    assert.equal(paths.filter((path) => path.startsWith(REQUIRED_RUNS_AT_HEAD)).length, requiredReads, `${label}: pr-require-checks runs read ${requiredReads} time(s)`);
    if (label === "unread") {
      assert.ok(checkRunReads <= 2, `${label}: a failed check-runs read is tried again once, no more: ${checkRunReads}`);
    } else {
      assert.equal(checkRunReads, 1, `${label}: check runs read once`);
    }
  }
});

test("a check-runs read that failed once is tried again for the next check of the same head", async () => {
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated")], headChecks: GREEN, reader: readerFor() });
  const checks = w.checks;
  let failed = 0;
  w.checks = async (method, path) => {
    if (path.startsWith(CHECK_RUNS_AT_HEAD) && failed === 0) {
      failed += 1;
      throw new Error("HTTP 502");
    }
    return checks(method, path);
  };
  const { code } = await run(w, TRUST_ENV);
  assert.equal(code, 0);
  assert.equal(failed, 1, "the first check-runs read failed");
  assert.equal(w.writes().at(-1)?.method, "DELETE", "the retried read finds the head green and the label comes off");
});

test("a needs-human ci-fix stop and a needs-session stop judged at one head share one check-runs read a run", async () => {
  const keyStatuses = [status("failure", ACTIONS_BOT, "2026-10-18T10:00:01Z", laneContext("ci-fix-escalated"))];
  const timeline = [labeled(BOT, "2026-10-18T10:00:00Z"), escalated("ci-fix-escalated"), sessionLabeled(BOT, "2026-10-18T10:00:01Z"), stopped("ci-fix-escalated", KEY)];
  const readerCalls = [];
  const w = world({ timeline, sessionNumbers: [8], keyStatuses, headChecks: GREEN, reader: readerFor({ calls: readerCalls }) });
  const { code, logs } = await run(w, TRUST_ENV);
  assert.equal(code, 0);
  assert.deepEqual(
    w.writes().filter((call) => call.method === "DELETE").map((call) => call.path),
    [`/repos/${REPO}/issues/7/labels/needs-human`, `/repos/${REPO}/issues/8/labels/needs-session`],
    logs.join("\n"),
  );
  assert.equal([...w.calls.map((call) => call.path), ...readerCalls].filter((path) => path.startsWith(CHECK_RUNS_AT_HEAD)).length, 1);
});

test("a protected-path or own-patch stop stays, even once the PR is mergeable after a trusted move with everything green", async () => {
  for (const reason of ["ci-fix-protected-path", "unexpected-path-staged", "conflict-patch-invalid", "conflict-patch-not-applied", "conflict-patch-protected-path"]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(reason)], mergeable: true, reader: readerFor() });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], reason);
  }
});

test("a security, intent or decision stop is never lifted, even after a trusted move with everything green", async () => {
  for (const reason of [
    "feedback-uncertain",
    "feedback-disputed",
    "feedback-unadjudicated",
    "feedback-question-intent",
    "feedback-question-design",
    "feedback-question-security",
    "feedback-round-cap",
    "feedback-round-cap-security",
    "feedback-uncertain-security",
    "feedback-disputed-security",
    "dependency-security-close",
    "dependency-escalate",
    "dependency-escalate-intent",
    "dependency-escalate-design",
    "dependency-escalate-security",
    "dependency-escalate-cost",
    "repeat-cap",
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(reason)], mergeable: true, reader: readerFor() });
    await run(w, TRUST_ENV);
    assert.deepEqual(w.writes(), [], reason);
  }
});

const threadReads = (w) => w.calls.filter((call) => /\/pulls\/7\/(comments|reviews)/.test(call.path));
const inlineTimeline = () => [reviewed(ACTIONS_BOT, "2026-10-18T09:00:00Z"), labeled(BOT, "2026-10-18T10:00:00Z"), escalated()];

test("a person's inline reply after a pr-merge label keeps it from coming off as head-moved", async () => {
  const w = world({ timeline: mergeEscalated(verifyBody(OLD)), reviewComments: [BOT_THREAD, reply(OWNER, "2026-10-18T12:00:00Z")] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a person's review submitted after the label keeps it, with no review comment", async () => {
  const w = world({ timeline: inlineTimeline(), reviews: [BOT_REVIEW, { ...replyReview(OWNER, "2026-10-18T12:00:00Z"), body: "Wait for me." }] });
  await run(w);
  assert.deepEqual(w.writes(), []);
});

test("a person's review comment edited after the label keeps it; one written and left before it does not", async () => {
  const edited = world({ timeline: inlineTimeline(), reviewComments: [reply(OWNER, "2026-10-18T09:30:00Z", "2026-10-18T12:00:00Z")] });
  await run(edited);
  assert.deepEqual(edited.writes(), []);
  const before = world({ timeline: inlineTimeline(), reviewComments: [reply(OWNER, "2026-10-18T09:30:00Z")], reviews: [replyReview(OWNER, "2026-10-18T09:30:00Z")] });
  await run(before);
  assert.equal(before.writes().at(-1)?.method, "DELETE");
});

test("a bot's inline reply or review after the label does not keep it", async () => {
  const w = world({
    timeline: inlineTimeline(),
    reviewComments: [BOT_THREAD, reply(CODEX_BOT, "2026-10-18T12:00:00Z")],
    reviews: [BOT_REVIEW, replyReview(CLAUDE_BOT, "2026-10-18T12:00:00Z")],
  });
  await run(w);
  assert.equal(w.writes().at(-1)?.method, "DELETE");
});

test("an inline reply by an unknown author, or at a time that does not parse, keeps it", async () => {
  for (const spoke of [reply(null, "2026-10-18T12:00:00Z"), reply(OWNER, "not a time")]) {
    const w = world({ timeline: inlineTimeline(), reviewComments: [spoke] });
    await run(w);
    assert.deepEqual(w.writes(), [], JSON.stringify(spoke.user));
  }
});

test("a failed review comment or review read keeps the label", async () => {
  for (const kind of ["comments", "reviews"]) {
    const w = world({ timeline: inlineTimeline(), threadsFail: kind });
    const { code } = await run(w);
    assert.equal(code, 1, kind);
    assert.deepEqual(w.writes(), [], kind);
  }
});

test("the thread reads run once each, since the label, and only when the timeline alone would clear", async () => {
  const clears = world({ timeline: inlineTimeline() });
  await run(clears);
  assert.deepEqual(
    threadReads(clears).map((call) => call.path),
    [`/repos/${REPO}/pulls/7/comments?since=2026-10-18T09:59:59Z&per_page=100&page=1`, `/repos/${REPO}/pulls/7/reviews?per_page=100&page=1`],
  );
  const spoke = world({ timeline: [...inlineTimeline(), commented(OWNER, "Wait.", "2026-10-18T12:00:00Z")] });
  await run(spoke);
  assert.deepEqual(threadReads(spoke), []);
  const holds = world({ timeline: inlineTimeline(), mainFiles: [{ filename: ".github/workflows/ci.yml" }] });
  await run(holds);
  assert.deepEqual(threadReads(holds), []);
});

test("a workflow-staged keep line names main's SHA and the first workflow file it changes", async () => {
  for (const [file, named] of [
    [{ filename: ".github/workflows/pr-merge.yml" }, ".github/workflows/pr-merge.yml"],
    [{ filename: "docs/old.yml", previous_filename: ".github/workflows/old.yml" }, ".github/workflows/old.yml"],
  ]) {
    const w = world({ timeline: inlineTimeline(), mainFiles: [{ filename: "README.md" }, file, { filename: ".github/workflows/later.yml" }] });
    const { logs } = await run(w);
    assert.ok(logs.includes(`clear-escalations: #7 kept: workflow-staged still holds at ${HEAD}: main ${MAIN} changes ${named}`), logs.join("\n"));
  }
  const many = Array.from({ length: 300 }, (_, i) => ({ filename: `f${i}` }));
  const cut = world({ timeline: inlineTimeline(), mainFiles: many });
  const { logs } = await run(cut);
  assert.ok(logs.includes(`clear-escalations: #7 kept: workflow-staged still holds at ${HEAD}: main ${MAIN}'s file listing against it may be cut short`), logs.join("\n"));
});

test("past the compare API's 300-file list, workflow-staged reads .github/workflows' tree at main's merge base and tip", async () => {
  const many = Array.from({ length: 300 }, (_, i) => ({ filename: `f${i}` }));
  const BASE = "3".repeat(40);
  const listing = JSON.parse(readFileSync(new URL("./fixtures/contents-listing.json", import.meta.url), "utf8")).dotGithub;
  const tree = (changes) => listing.map((entry) => (entry.name in changes ? { ...entry, sha: changes[entry.name] } : entry));
  const same = world({ timeline: inlineTimeline(), mainFiles: many, mergeBase: BASE, dotGithub: { [BASE]: listing, [MAIN]: tree({ scripts: "9".repeat(40) }) } });
  await run(same);
  assert.equal(same.writes().at(-1)?.method, "DELETE", "an unchanged workflows tree takes the label off");
  const moved = world({ timeline: inlineTimeline(), mainFiles: many, mergeBase: BASE, dotGithub: { [BASE]: listing, [MAIN]: tree({ workflows: "8".repeat(40) }) } });
  const kept = await run(moved);
  assert.ok(kept.logs.includes(`clear-escalations: #7 kept: workflow-staged still holds at ${HEAD}: main ${MAIN} changes .github/workflows`), kept.logs.join("\n"));
  assert.ok(!moved.writes().some((write) => write.method === "DELETE"), "a changed workflows tree keeps the label");
});

test("a person's reply or review on the second page of either listing keeps it", async () => {
  const botComments = Array.from({ length: 100 }, (_, i) => ({ ...BOT_THREAD, id: 1000 + i, created_at: "2026-10-18T11:00:00Z", updated_at: "2026-10-18T11:00:00Z" }));
  const botReviews = Array.from({ length: 100 }, (_, i) => ({ ...BOT_REVIEW, id: 2000 + i, submitted_at: "2026-10-18T11:00:00Z" }));
  for (const [reviewComments, reviews, which] of [
    [[...botComments, reply(OWNER, "2026-10-18T12:00:00Z")], botReviews, "comments"],
    [botComments, [...botReviews, replyReview(OWNER, "2026-10-18T12:00:00Z")], "reviews"],
  ]) {
    const w = world({ timeline: inlineTimeline(), reviewComments, reviews });
    await run(w);
    assert.deepEqual(w.writes(), [], which);
    assert.ok(threadReads(w).some((call) => call.path.includes(`/${which}`) && call.path.endsWith("page=2")), which);
  }
});

test("a person's inline reply keeps enable-auto-merge's label without spending a reader run", async () => {
  const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence: clean, reviewComments: [BOT_THREAD, reply(OWNER, "2026-10-18T12:00:00Z")] });
  const { logs } = await run(w, NATIVE);
  assert.deepEqual(w.writes(), []);
  assert.deepEqual(w.reads, []);
  assert.ok(logs.includes("clear-escalations: #7 kept: kyle-sexton commented or reviewed after needs-human went on"), logs.join("\n"));
});

test("a refusal cleared by the reader reads the review threads again right before the removal", async () => {
  const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence: clean });
  await run(w, NATIVE);
  assert.deepEqual(w.writes().at(-1), DELETE);
  assert.equal(threadReads(w).length, 4);
});

test("a thread opened, or a person's reply, while the gate's reader runs keeps enable-auto-merge's label", async () => {
  for (const [label, landed, kept] of [
    ["a thread opened", () => ({ ...BOT_THREAD, id: 103, created_at: new Date().toISOString(), updated_at: new Date().toISOString() }), "a review thread was opened by github-actions[bot] while its reads ran"],
    ["a person's reply", () => reply(OWNER, "2026-10-18T12:00:00Z"), "kyle-sexton commented or reviewed after needs-human went on"],
  ]) {
    const reviewComments = [BOT_THREAD];
    const evidence = (pull) => {
      reviewComments.push(landed());
      return clean(pull);
    };
    const w = world({ timeline: nativeEscalated(UNBOUND), author: BOT, evidence, reviewComments });
    const { logs } = await run(w, NATIVE);
    assert.deepEqual(w.writes(), [], label);
    assert.equal(w.reads.length, 1, label);
    assert.ok(logs.includes(`clear-escalations: #7 kept: ${kept}`), `${label}: ${logs.join("\n")}`);
  }
});

test("a person's reply inside an existing thread after feedback-not-landed's own thread read keeps the label", async () => {
  const reviewComments = [BOT_THREAD];
  const trusted = readerFor();
  const reader = async (method, path) => {
    if (reviewComments.length === 1) {
      reviewComments.push(reply(OWNER, "2026-10-18T12:00:00Z"));
    }
    return trusted(method, path);
  };
  const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), notLanded()], reviewComments, reader });
  const { logs } = await run(w, TRUST_ENV);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.includes("clear-escalations: #7 kept: kyle-sexton commented or reviewed after needs-human went on"), logs.join("\n"));
  assert.equal(threadReads(w).filter((call) => call.path.includes("/comments?")).length, 2);
});

test("a person's comment written before the label and edited after it, or in the label's own second, keeps it", async () => {
  for (const spoke of [
    commented(OWNER, "Looks fine. Edit: wait for me.", "2026-10-18T09:00:00Z", "2026-10-18T12:00:00Z"),
    commented(OWNER, "Wait.", "2026-10-18T10:00:00Z"),
  ]) {
    const w = world({ timeline: [labeled(BOT, "2026-10-18T10:00:00Z"), escalated(), spoke] });
    await run(w);
    assert.deepEqual(w.writes(), [], spoke.body);
  }
});

const sessionLabeled = (actor, at = "2026-10-18T10:00:00Z") => ({ event: "labeled", actor, label: { name: "needs-session" }, created_at: at });
const stopBody = (reason, head = HEAD, activity = escalationActivity(reason)) =>
  `<!-- pr-unblock:lane-stopped activity=${activity} -->\nThe pr-unblock lane stopped \`${activity}\` on this pull request: why. The lane labels it \`needs-session\` for a session builder, who makes the change this lane cannot, and the run ends in a failing \`pr-unblock/${activity}\` status on the head the lane gated.\n\n- Reason: \`${reason}\`\n- Head: \`${head}\`\n- Run: https://github.com/${REPO}/actions/runs/1\n`;
const stopped = (reason = "ci-fix-escalated", head = HEAD) => commented(BOT, stopBody(reason, head), "2026-10-18T10:00:02Z");
const status = (state, creator = ACTIONS_BOT, at = "2026-10-18T11:00:00Z", context = "pr-unblock/fix-ci") => ({ context, state, creator, created_at: at });
const sessionWorld = (options) => world({ numbers: [], sessionNumbers: [8], ...options });

test("a rung-0 ci-fix-escalated stop whose same-head retry landed leaves the PR without needs-session, with no comment", async () => {
  assert.equal(ROUTES["ci-fix-escalated"].label, "needs-session");
  const w = sessionWorld({ timeline: [sessionLabeled(BOT), stopped()], statuses: [status("success"), status("failure")] });
  const { code, logs } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(w.writes(), [{ method: "DELETE", path: `/repos/${REPO}/issues/8/labels/needs-session`, body: undefined }]);
  assert.ok(logs.some((line) => /#8 needs-session cleared: ci-fix-escalated no longer fails pr-unblock\/fix-ci/.test(line)), logs.join("\n"));
});

test("a needs-session stop whose failing status still stands keeps the label", async () => {
  for (const statuses of [[status("failure")], [status("error"), status("success")], [], [status("success", OWNER), status("failure")]]) {
    const w = sessionWorld({ timeline: [sessionLabeled(BOT), stopped()], statuses });
    const { code, logs } = await run(w);
    assert.equal(code, 0);
    assert.deepEqual(w.writes(), [], JSON.stringify(statuses));
    assert.ok(logs.some((line) => /#8 needs-session kept: ci-fix-escalated still fails/.test(line)), logs.join("\n"));
  }
});

test("a success from before the stop keeps needs-session: the stop's failure posts in another job", async () => {
  const earlier = commented(BOT, stopBody("ci-fix-escalated"), "2026-10-18T10:00:02Z", "2026-10-18T12:00:00Z");
  const w = sessionWorld({ timeline: [sessionLabeled(BOT), earlier], statuses: [status("success")] });
  const { logs } = await run(w);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.some((line) => /#8 needs-session kept: .*no success since the stop/.test(line)), logs.join("\n"));
});

test("at most SESSION_CHECKS_PER_RUN pull requests are read a run, kept ones included, and the offset moves", async () => {
  const sessionNumbers = [1, 2, 3, 4, 5, 6, 7];
  const readBy = async (GITHUB_RUN_NUMBER) => {
    const w = world({ numbers: [], sessionNumbers, timeline: [sessionLabeled(BOT), stopped()], statuses: [status("failure")] });
    const { logs } = await run(w, { GITHUB_RUN_NUMBER });
    assert.deepEqual(w.writes(), []);
    assert.equal(logs.filter((line) => /needs-session not checked: 5 read this run/.test(line)).length, sessionNumbers.length - SESSION_CHECKS_PER_RUN);
    return w.calls.filter((call) => call.path.includes("/timeline")).map((call) => Number(/\/issues\/(\d+)\//.exec(call.path)[1]));
  };
  assert.deepEqual(await readBy("0"), [1, 2, 3, 4, 5]);
  assert.deepEqual(await readBy("3"), [4, 5, 6, 7, 1]);
});

test("a needs-session a person added, or one with no lane stop since it went on, is kept", async () => {
  for (const timeline of [
    [sessionLabeled(OWNER), stopped()],
    [commented(BOT, stopBody("ci-fix-escalated"), "2026-10-18T09:00:00Z"), sessionLabeled(BOT)],
    [sessionLabeled(BOT), stopped("ci-fix-round-cap")],
  ]) {
    const w = sessionWorld({ timeline, statuses: [status("success")] });
    await run(w);
    assert.deepEqual(w.writes(), [], JSON.stringify(timeline));
  }
});

const NEW_HEAD_GREEN = [check("test-node", "success"), check("ci-status", "failure", { id: 2 })];
const laneContext = (reason) => `pr-unblock/${escalationActivity(reason)}`;

test("a needs-session stop on an older head comes off once the new head carries no failing status and its checks pass", async () => {
  for (const reason of ["ci-fix-escalated", "dependency-round-cap"]) {
    assert.equal(ROUTES[reason].label, "needs-session");
    const keyStatuses = [status("failure", ACTIONS_BOT, "2026-10-18T10:00:01Z", laneContext(reason))];
    const w = sessionWorld({ timeline: [sessionLabeled(BOT), stopped(reason, KEY)], keyStatuses, headChecks: NEW_HEAD_GREEN });
    const { code, logs } = await run(w);
    assert.equal(code, 0);
    assert.deepEqual(w.writes(), [{ method: "DELETE", path: `/repos/${REPO}/issues/8/labels/needs-session`, body: undefined }], reason);
    const cleared = new RegExp(`#8 needs-session cleared: ${reason} stopped at ${KEY}, and no ${laneContext(reason)} status fails at the new head ${HEAD}; no check other than CI Status fails`);
    assert.ok(logs.some((line) => cleared.test(line)), logs.join("\n"));
  }
});

test("a red CI Status and its ci-status alias are not counted either", async () => {
  const headChecks = [check("test-node", "success"), check("CI Status", "failure", { id: 2 }), check("ci-status", "failure", { id: 3 })];
  const keyStatuses = [status("failure", ACTIONS_BOT, "2026-10-18T10:00:01Z", laneContext("ci-fix-escalated"))];
  const w = sessionWorld({ timeline: [sessionLabeled(BOT), stopped("ci-fix-escalated", KEY)], keyStatuses, headChecks });
  assert.equal((await run(w)).code, 0);
  assert.deepEqual(w.writes(), [{ method: "DELETE", path: `/repos/${REPO}/issues/8/labels/needs-session`, body: undefined }]);
});

test("a new head keeps needs-session while the stop's status fails there or its checks do not pass", async () => {
  for (const [options, kept] of [
    [{ statuses: [status("failure")], headChecks: NEW_HEAD_GREEN }, /pr-unblock\/fix-ci reads failure at the new head/],
    [{ statuses: [status("pending"), status("success")], headChecks: NEW_HEAD_GREEN }, /pr-unblock\/fix-ci reads pending at the new head/],
    [{ headChecks: RED }, /stays at the new head: a check other than CI Status fails/],
    [{ headChecks: [check("ci-status", "failure")] }, /stays at the new head/],
    [{ headChecks: [{ ...check("test-node", "success"), status: "in_progress", conclusion: null }] }, /stays at the new head/],
    [{ headChecks: new Error("HTTP 403") }, /stays at the new head/],
  ]) {
    const w = sessionWorld({ timeline: [sessionLabeled(BOT), stopped("ci-fix-escalated", KEY)], keyStatuses: [status("failure")], ...options });
    const { code, logs } = await run(w);
    assert.equal(code, 0);
    assert.deepEqual(w.writes(), [], String(kept));
    assert.ok(logs.some((line) => /#8 needs-session kept: /.test(line) && kept.test(line)), logs.join("\n"));
  }
});

test("a dependency-workflow-unpinned stop keeps needs-session on a new head; only its same-head clear removes it", async () => {
  const reason = "dependency-workflow-unpinned";
  const context = laneContext(reason);
  const failed = status("failure", ACTIONS_BOT, "2026-10-18T10:00:01Z", context);
  const kept = sessionWorld({ timeline: [sessionLabeled(BOT), stopped(reason, KEY)], keyStatuses: [failed], headChecks: NEW_HEAD_GREEN });
  const { logs } = await run(kept);
  assert.deepEqual(kept.writes(), []);
  assert.ok(logs.some((line) => /#8 needs-session kept: dependency-workflow-unpinned stopped at .*only its lane's clear on that head/.test(line)), logs.join("\n"));
  const lifted = sessionWorld({ timeline: [sessionLabeled(BOT), stopped(reason, KEY)], keyStatuses: [status("success", ACTIONS_BOT, undefined, context), failed] });
  await run(lifted);
  assert.deepEqual(lifted.writes(), [{ method: "DELETE", path: `/repos/${REPO}/issues/8/labels/needs-session`, body: undefined }]);
});

test("a needs-session stop whose head statuses do not read keeps the label without failing the run", async () => {
  const w = sessionWorld({ timeline: [sessionLabeled(BOT), stopped()], statuses: new Error("HTTP 403") });
  const { code, logs } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(w.writes(), []);
  assert.ok(logs.some((line) => /::warning title=clear-escalations::#8: HTTP 403/.test(line)), logs.join("\n"));
});

const NOTE_ROOT = { databaseId: 41898282 };
const gqlComment = (createdAt, __typename, login) => ({ createdAt, author: { __typename, login } });
const noteThread = ({ resolved = true, commit = HEAD } = {}) => ({
  isResolved: resolved,
  root: { nodes: [{ author: NOTE_ROOT, body: "<!-- pr-verify:fail-note -->\nThe verifier's note.", createdAt: "2026-11-18T01:20:00Z", originalCommit: { oid: commit } }] },
  comments: {
    totalCount: 3,
    nodes: [gqlComment("2026-11-18T01:20:00Z", "Bot", "github-actions"), gqlComment("2026-11-18T01:47:48Z", "User", "kyle-sexton"), gqlComment("2026-11-18T01:58:58Z", "Bot", "melodic-automation-lanes")],
  },
});
const findingThread = ({ resolved = false, laneAt } = {}) => ({
  isResolved: resolved,
  root: { nodes: [{ author: { databaseId: 41898283 }, body: "A finding.", createdAt: "2026-11-18T01:10:00Z", originalCommit: { oid: HEAD } }] },
  comments: { totalCount: 1, nodes: [gqlComment("2026-11-18T01:10:00Z", "Bot", "claude"), ...(laneAt ? [gqlComment(laneAt, "Bot", "melodic-automation-lanes")] : [])] },
});
const bodyEdit = (editor, editedAt = "2026-11-18T01:40:00Z") => ({ editedAt, editor });
const KYLE_EDIT = bodyEdit({ __typename: "User", login: "kyle-sexton", databaseId: PERSON_ID });
const PASSED = { head: HEAD, refusal: null, ineligible: null, reviews: null, atHead: ["fail", "pass-notes"], supersededAtHead: true };
let outputs = 0;
const outputFile = () => join(TRUSTED_DIR, `output-${(outputs += 1)}`);
const settled = (reason = "feedback-disputed", options = {}) =>
  sessionWorld({
    timeline: [sessionLabeled(BOT, "2026-11-18T01:59:00Z"), commented(BOT, stopBody(reason), "2026-11-18T01:59:02Z")],
    statuses: [status("failure", ACTIONS_BOT, "2026-11-18T01:59:01Z", "pr-unblock/address-feedback")],
    sessionThreads: [noteThread()],
    edits: [KYLE_EDIT],
    evidence: () => PASSED,
    ...options,
  });

test("a feedback stop pr-verify settled gets its status cleared first, and its label comes off once that success lands", async () => {
  for (const reason of ["feedback-disputed", "feedback-untaken-threads", "feedback-uncertain"]) {
    assert.equal(ROUTES[reason].label, "needs-session");
    const failing = status("failure", ACTIONS_BOT, "2026-11-18T01:59:01Z", "pr-unblock/address-feedback");
    const w = settled(reason);
    const output = outputFile();
    const { code, logs } = await run(w, { TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output });
    assert.equal(code, 0);
    assert.equal(readFileSync(output, "utf8"), `${MENDED_OUTPUT}=${HEAD}\n`, "the head goes to report-escalation.sh clear");
    assert.deepEqual(w.writes(), [], `${reason}: the label waits for the status clear\n${logs.join("\n")}`);
    assert.ok(logs.some((line) => /#8 needs-session kept until its status clears: pr-verify passed .* after a trusted body edit superseded its FAIL/.test(line)), logs.join("\n"));
    assert.deepEqual(
      w.reads.map(({ pull }) => [pull.number, pull.headRefOid]),
      [[8, HEAD]],
      "one reader run, at the stop's head",
    );
    const success = status("success", ACTIONS_BOT, "2026-11-18T02:30:00Z", "pr-unblock/address-feedback");
    assert.match(unblockHold(unblockStops([failing])), /pr-unblock\/address-feedback is failure/);
    assert.equal(unblockHold(unblockStops([success, failing])), null, "enable-auto-merge no longer holds the head");
    const next = settled(reason, { statuses: [success, failing] });
    const nextOutput = outputFile();
    await run(next, { TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: nextOutput });
    assert.deepEqual(next.writes(), [{ method: "DELETE", path: `/repos/${REPO}/issues/8/labels/needs-session`, body: undefined }], `${reason}: the next run lifts the label`);
    assert.equal(existsSync(nextOutput), false, "a cleared status is not cleared again");
    assert.equal(next.reads.length, 0, "the same-head lift spends no reader run");
  }
});

test("a status clear that failed is requested again on the next run, and never once a condition fails", async () => {
  const failing = status("failure", ACTIONS_BOT, "2026-11-18T01:59:01Z", "pr-unblock/address-feedback");
  for (let tick = 0; tick < 2; tick += 1) {
    const w = settled("feedback-disputed", { statuses: [failing] });
    const output = outputFile();
    await run(w, { TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output });
    assert.equal(readFileSync(output, "utf8"), `${MENDED_OUTPUT}=${HEAD}\n`, `tick ${tick}: the head is handed to the clear again`);
    assert.deepEqual(w.writes(), [], `tick ${tick}: the label stays`);
  }
  const lapsed = settled("feedback-disputed", { statuses: [failing], sessionThreads: [noteThread(), findingThread()] });
  const output = outputFile();
  await run(lapsed, { TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output });
  assert.equal(existsSync(output), false, "a new open thread stops the retry");
  assert.deepEqual(lapsed.writes(), []);
});

test("a settled-looking feedback stop keeps needs-session when any one condition fails", async () => {
  const BOT_EDIT = bodyEdit({ __typename: "Bot", login: "melodic-automation-lanes", databaseId: APP_ID });
  for (const [name, options, env, kept] of [
    ["an untrusted person edited the body", { edits: [KYLE_EDIT, bodyEdit({ __typename: "User", login: "someone", databaseId: 999 }, "2026-11-18T01:41:00Z")] }, {}, /no trusted person edited the body/],
    ["only an untrusted person edited it", { edits: [bodyEdit({ __typename: "User", login: "someone", databaseId: 999 })] }, {}, /no trusted person edited the body/],
    ["a bot edited the body", { edits: [BOT_EDIT] }, {}, /no trusted person edited the body/],
    ["the only edit predates the FAIL", { edits: [bodyEdit(KYLE_EDIT.editor, "2026-11-18T01:00:00Z")] }, {}, /no trusted person edited the body/],
    ["the pass is older than the FAIL", { evidence: () => ({ ...PASSED, refusal: "verify:fail", atHead: ["fail", "pass"], supersededAtHead: false }) }, {}, /no counted pass at .* supersedes its FAIL/],
    ["a pass at the head did not supersede the FAIL there", { evidence: () => ({ ...PASSED, supersededAtHead: false }) }, {}, /no counted pass at .* supersedes its FAIL/],
    ["the reader read another head", { evidence: () => ({ ...PASSED, head: KEY }) }, {}, /no counted pass/],
    ["a non-verifier thread is open", { sessionThreads: [noteThread(), findingThread()] }, {}, /1 review thread\(s\) are unresolved/],
    ["a fail-note thread is open", { sessionThreads: [noteThread({ resolved: false })] }, {}, /1 review thread\(s\) are unresolved/],
    ["the lane answered a non-verifier thread before the stop", { sessionThreads: [noteThread(), findingThread({ resolved: true, laneAt: "2026-11-18T01:58:50Z" })] }, {}, /not a pr-verify fail note/],
    ["no fail-note thread", { sessionThreads: [findingThread({ resolved: true })] }, {}, /no pr-verify fail-note thread/],
    ["the trusted list does not read", {}, { TRUSTED_ACTORS_PATH: "/nonexistent/trusted-actors.json" }, /trusted-actor list did not read/],
  ]) {
    const w = settled("feedback-disputed", options);
    const output = outputFile();
    const { code, logs } = await run(w, { TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output, ...env });
    assert.equal(code, 0, name);
    assert.deepEqual(w.writes(), [], name);
    assert.equal(existsSync(output), false, `${name}: no head goes to the status clear`);
    assert.ok(logs.some((line) => /#8 needs-session kept: feedback-disputed still fails/.test(line) && kept.test(line)), `${name}\n${logs.join("\n")}`);
  }
});

test("only the three feedback stops are mended this way, and only at their own head", async () => {
  const other = settled("ci-fix-escalated");
  const output = outputFile();
  const { logs } = await run(other, { TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output });
  assert.deepEqual(other.writes(), []);
  assert.equal(existsSync(output), false, "no head goes to the status clear");
  assert.equal(other.reads.length, 0, "no reader run for a stop pr-verify does not settle");
  assert.ok(logs.some((line) => /#8 needs-session kept: ci-fix-escalated still fails .*not a stop pr-verify settles/.test(line)), logs.join("\n"));
  const security = settled("feedback-disputed-security");
  await run(security, { TRUSTED_ACTORS_PATH: TRUSTED });
  assert.deepEqual(security.writes(), [], "a security stop routes to needs-human, never to this mend");
});
