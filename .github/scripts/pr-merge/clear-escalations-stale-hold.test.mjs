import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";

import { bound, fakeActions, laneRun, recordEntry } from "../lib/lane-binding.fixtures.mjs";
import { chain, DIFF_TEXT, LISTED } from "./capped-compare.fixture.mjs";
import { main, patchTouches } from "./clear-escalations.mjs";
import { DIFF } from "./merge-holds.mjs";

const REPO = "melodic-software/claude-code-plugins";
const ACTIONS_BOT = { login: "github-actions[bot]", type: "Bot" };
const APP = { login: "melodic-automation-lanes[bot]", type: "Bot" };
const OWNER = { login: "kyle-sexton", type: "User" };
const PERSON = { login: "kyle-sexton", id: 153232337, type: "User" };
const APP_ACTOR = { login: APP.login, id: 337595936, type: "Bot" };
const MAIN = "a".repeat(40);
const HEAD = "b".repeat(40);
const OLD = "c".repeat(40);
const LABELED_AT = "2026-10-18T10:00:00Z";

const TRUSTED_DIR = mkdtempSync(join(tmpdir(), "clear-escalations-stale-"));
after(() => rmSync(TRUSTED_DIR, { recursive: true, force: true }));
const TRUSTED = join(TRUSTED_DIR, "trusted-actors.json");
writeFileSync(
  TRUSTED,
  JSON.stringify({
    version: 1,
    actors: [
      { id: PERSON.id, login: PERSON.login, kind: "human" },
      { id: APP_ACTOR.id, login: APP.login, kind: "bot" },
    ],
  }),
);
const ENV = {
  GITHUB_REPOSITORY: REPO,
  KILL_SWITCH: "proceed",
  TRACKER_CONFIG: "/nonexistent/work-items.yaml",
  TRUSTED_ACTORS_PATH: TRUSTED,
  BABYSIT_VERIFY_GH_TOKEN: "job-token",
};

const commented = (user, body, at) => ({ event: "commented", user, actor: user, body, created_at: at, updated_at: at });
const hold = (sha, at = "2026-10-18T10:00:02Z") =>
  commented(
    ACTIONS_BOT,
    `<!-- claude-lane-hold lane=claude-security-review sha=${sha} criteria=critical-security -->\n**claude-security-review** holds this pull request for a person.\n\nclaude-lane: claude-security-review`,
    at,
  );
const summary = (critical = "critical-findings: 0") =>
  commented(
    ACTIONS_BOT,
    `<!-- claude-lane-reviewed-head lane=claude-security-review sha=${HEAD} -->\n**claude-security-review** reviewed \`${HEAD}\`: 1 finding(s), 1 as inline comments.\n\n${critical}\n\nclaude-lane: claude-security-review`,
    "2026-10-18T11:20:00Z",
  );
const baseTimeline = () => [{ event: "labeled", actor: ACTIONS_BOT, label: { name: "needs-human" }, created_at: LABELED_AT }, hold(OLD), summary()];

const POSTED_AT = "2026-10-01T00:00:00Z";
const thread = (isResolved, author, body, path = "plugins/x/z.py", commit = HEAD, line = 12) => ({
  isResolved,
  path,
  comments: { nodes: [{ author, body, createdAt: POSTED_AT, lastEditedAt: null, originalCommit: { oid: commit }, originalLine: line, originalStartLine: null }] },
});
const securityThread = (severity, isResolved = false, path = undefined, commit = undefined, line = undefined) =>
  thread(isResolved, { __typename: "Bot", login: "github-actions" }, `${severity}\n\nA finding.\n\nclaude-lane: claude-security-review`, path, commit, line);
const codeThread = thread(false, { __typename: "Bot", login: "github-actions" }, "A code finding.\n\nclaude-lane: claude-review");
const heldFinding = () => securityThread("severity: CRITICAL", true, "plugins/x/y.py", OLD);
const baseThreads = () => [securityThread("severity: SUGGESTION"), heldFinding(), codeThread];
const FIX_PATCH = "@@ -10,5 +10,5 @@ def f():\n     a = 1\n     b = 2\n-    run(user_input)\n+    run(quote(user_input))\n     c = 3\n     d = 4";
const baseHeldCompare = () => ({ total_commits: 1, commits: [{ sha: HEAD, parents: [{ sha: OLD }] }], files: [{ filename: "plugins/x/y.py", patch: FIX_PATCH }] });
const baseOwnCompare = () => ({ total_commits: 2, commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }] }] });

const completeNotice = (lane, scope = "scope=whole") => ({
  annotation_level: "notice",
  title: "claude-lane-review-complete",
  message: `claude-lane-review-complete lane=${lane} sha=${HEAD} findings=1 inline=1 ${scope} account=fallback`,
});
const baseLanes = () => ({
  "pr-review-hosted.yml": { check: "PR Review / review-status", conclusion: "success", notes: [completeNotice("claude-review")] },
  "pr-review-security-hosted.yml": { check: "PR Review Security / review-status", conclusion: "success", notes: [completeNotice("claude-security-review")] },
});

const push = (actor, sha, at) => ({ activity_type: "push", actor, after: sha, timestamp: at });
const basePushes = () => [push(PERSON, HEAD, "2026-10-18T11:00:00Z"), push(PERSON, OLD, "2026-10-18T09:50:00Z"), { activity_type: "branch_creation", actor: PERSON, after: "e".repeat(40), timestamp: "2026-10-18T08:00:00Z" }];

function world({ later = {}, timeline = baseTimeline(), reviews = [], threads = baseThreads(), lanes = baseLanes(), pushes = basePushes(), headFiles = [{ filename: "plugins/x/y.py" }], heldCompare = baseHeldCompare(), heldDiff = null, ownCompare = baseOwnCompare(), fixFiles = [{ filename: "plugins/x/y.py" }], mergeBase, listings = {} } = {}) {
  const calls = [];
  const seen = { pull: 0, timeline: 0 };
  const pageOf = (path) => {
    const match = /[?&]per_page=100&page=(\d+)$/.exec(path);
    return match === null ? null : Number(match[1]);
  };
  const pagedCompare = (compare, page) => {
    if (!Array.isArray(compare?.pages)) {
      return compare;
    }
    return page === null ? compare.pages[0] : (compare.pages[page - 1] ?? { ...compare.pages[0], commits: [] });
  };
  const github = async (method, path, body, headers) => {
    calls.push(headers === undefined ? { method, path, body } : { method, path, body, headers });
    const page = pageOf(path);
    const route = path.replace(/[?&]per_page=100&page=\d+$/, "");
    const first = path.endsWith("page=1");
    if (method === "GET" && route === `/repos/${REPO}/git/ref/heads/main`) {
      return { ref: "refs/heads/main", object: { sha: MAIN } };
    }
    if (method === "GET" && route === `/repos/${REPO}/issues?state=open&labels=needs-human`) {
      return first ? [{ number: 7, pull_request: {} }] : [];
    }
    if (method === "GET" && route === `/repos/${REPO}/issues?state=open&labels=needs-session`) {
      return [];
    }
    if (method === "GET" && route === `/repos/${REPO}/issues/7/timeline`) {
      if (first) {
        seen.timeline += 1;
      }
      return first ? (seen.timeline > 1 ? (later.timeline ?? timeline) : timeline) : [];
    }
    if (method === "GET" && route === `/repos/${REPO}/pulls/7`) {
      seen.pull += 1;
      return { number: 7, state: "open", user: OWNER, base: { ref: "main", sha: MAIN }, head: { sha: seen.pull > 1 ? (later.head ?? HEAD) : HEAD, ref: "feat/x", repo: { full_name: REPO } }, labels: [{ name: "needs-human" }] };
    }
    if (method === "GET" && route === `/repos/${REPO}/compare/${MAIN}...${HEAD}`) {
      return { files: headFiles, ...(mergeBase && { merge_base_commit: { sha: mergeBase } }) };
    }
    const listed = new RegExp(`^/repos/${REPO}/contents/\\.github/workflows\\?ref=([0-9a-f]{40})$`).exec(path)?.[1];
    if (method === "GET" && listed !== undefined) {
      if (!(listed in listings)) throw new Error(`GET ${path} failed with status 404`);
      return structuredClone(listings[listed]);
    }
    if (method === "GET" && route === `/repos/${REPO}/compare/${OLD}...${HEAD}`) {
      if (headers?.Accept === DIFF) {
        if (heldDiff === null) throw new Error(`unexpected diff read ${path}`);
        return heldDiff;
      }
      return pagedCompare(heldCompare, page);
    }
    if (method === "GET" && route === `/repos/${REPO}/compare/main...${HEAD}`) {
      return pagedCompare(ownCompare, page);
    }
    if (method === "GET" && route === `/repos/${REPO}/commits/${HEAD}`) {
      const files = page === null ? fixFiles.slice(0, 300) : fixFiles.slice((page - 1) * 100, page * 100);
      return { ...COMMIT_SAMPLE, sha: HEAD, files };
    }
    if (method === "POST" && path === "/graphql") {
      return { data: { repository: { pullRequest: { reviewThreads: { nodes: threads, pageInfo: { hasNextPage: false } } } } } };
    }
    if (method === "GET" && route === `/repos/${REPO}/pulls/7/reviews`) {
      return first ? reviews : [];
    }
    if (method === "GET" && /^\/repos\/[^/]+\/[^/]+\/pulls\/7\/(comments\?since=[^&]+|reviews)$/.test(route)) {
      return [];
    }
    if (method === "POST" || method === "DELETE") {
      return null;
    }
    throw new Error(`unexpected ${method} ${path}`);
  };
  const checks = async (method, path) => {
    calls.push({ method, path, token: "checks" });
    for (const [file, lane] of Object.entries(lanes)) {
      const id = file.length;
      if (path === `/repos/${REPO}/actions/workflows/${file}/runs?event=pull_request&head_sha=${HEAD}&per_page=100`) {
        return { workflow_runs: lane === null ? [] : [{ id, head_sha: HEAD, head_repository: { full_name: REPO } }] };
      }
      if (path === `/repos/${REPO}/actions/runs/${id}/jobs?filter=latest&per_page=100`) {
        return { jobs: [{ id: id * 10, name: lane.check, status: "completed", conclusion: lane.conclusion }] };
      }
      if (path === `/repos/${REPO}/check-runs/${id * 10}/annotations?per_page=100`) {
        return lane.notes;
      }
    }
    throw new Error(`unexpected checks ${method} ${path}`);
  };
  const reader = async (method, path) => {
    const page = /^(.*?)(?:&after=c(\d+))?$/.exec(path);
    if (method === "GET" && page[1] === `/repos/${REPO}/activity?ref=${encodeURIComponent("refs/heads/feat/x")}&direction=desc&per_page=100`) {
      const n = Number(page[2] ?? 0);
      const next = pushes.length > (n + 1) * 100 ? `<https://api.github.com/repositories/1/activity?after=c${n + 1}>; rel="next"` : null;
      return Object.defineProperty(pushes.slice(n * 100, n * 100 + 100), Symbol.for("github.link"), { value: next });
    }
    throw new Error(`unexpected reader ${method} ${path}`);
  };
  return { calls, github, checks, reader, writes: () => calls.filter((call) => call.method !== "GET" && call.path !== "/graphql") };
}

const run = async (w, laneReads = undefined) => {
  const logs = [];
  const original = console.log;
  console.log = (line) => logs.push(line);
  try {
    const code = await main({ env: ENV, github: w.github, checks: w.checks, reader: w.reader, verify: async () => null, laneReads });
    return { code, log: logs.join("\n") };
  } finally {
    console.log = original;
  }
};

const assertKept = async (w, why) => {
  const { code, log } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(w.writes(), []);
  assert.match(log, new RegExp(`#7 kept: ${why}`));
};

test("a hold at an older head comes off once a person's push passes both review lanes with no CRITICAL finding", async () => {
  const w = world();
  const { code } = await run(w);
  assert.equal(code, 0);
  const [comment, removal] = w.writes();
  assert.equal(w.writes().length, 2);
  assert.equal(comment.path, `/repos/${REPO}/issues/7/comments`);
  assert.equal(comment.body.body.split("\n")[0], `<!-- pr-pipeline needs-human-cleared reason=stale-review-hold head=${HEAD} -->`);
  assert.match(comment.body.body, new RegExp(`it held \`${OLD}\``));
  assert.match(comment.body.body, /kyle-sexton moved the head/);
  assert.deepEqual(removal, { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("the hold stays when the new head still carries the finding", async () => {
  await assertKept(world({ timeline: [...baseTimeline(), hold(HEAD, "2026-10-18T11:30:00Z")] }), `a review lane holds the current head ${HEAD}`);
  const notes = [completeNotice("claude-security-review"), { annotation_level: "notice", message: `claude-lane-hold lane=claude-security-review sha=${HEAD} criteria=critical-security label=needs-human` }];
  await assertKept(world({ lanes: { ...baseLanes(), "pr-review-security-hosted.yml": { ...baseLanes()["pr-review-security-hosted.yml"], notes } } }), `claude-security-review holds ${HEAD}`);
  for (const severity of ["severity: CRITICAL", "severity: SUGGESTION\nseverity: IMPORTANT", "no severity line"]) {
    await assertKept(world({ threads: [...baseThreads(), securityThread(severity)] }), "1 unresolved claude-security-review finding\\(s\\) at CRITICAL or with no one readable severity");
  }
  await assertKept(world({ timeline: [...baseTimeline().slice(0, 2), summary("critical-findings: 1")] }), `the security lane's summary of ${HEAD} does not read critical-findings: 0`);
});

test("an unresolved IMPORTANT security thread no longer keeps the hold", async () => {
  const w = world({ threads: [...baseThreads(), securityThread("severity: IMPORTANT")] });
  await run(w);
  assert.deepEqual(
    w.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
});

test("the hold stays while the review lanes have not passed on the new head", async () => {
  const lanes = baseLanes();
  await assertKept(world({ lanes: { ...lanes, "pr-review-security-hosted.yml": { ...lanes["pr-review-security-hosted.yml"], conclusion: "failure" } } }), `claude-security-review has not passed on ${HEAD}`);
  await assertKept(world({ lanes: { ...lanes, "pr-review-hosted.yml": null } }), `claude-review has not run on ${HEAD}`);
  await assertKept(world({ lanes: { ...lanes, "pr-review-hosted.yml": { ...lanes["pr-review-hosted.yml"], notes: [] } } }), `claude-review recorded no one review of ${HEAD}`);
  const incremental = [completeNotice("claude-security-review", `scope=incremental since=${OLD}`)];
  await assertKept(world({ lanes: { ...lanes, "pr-review-security-hosted.yml": { ...lanes["pr-review-security-hosted.yml"], notes: incremental } } }), `claude-security-review reviewed only part of ${HEAD}`);
});

test("a hold comes off when the push that landed the held head is past the first activity page", async () => {
  const between = Array.from({ length: 99 }, (_, i) => push(PERSON, "d".repeat(40), new Date(Date.parse("2026-10-18T10:59:00Z") - i * 1000).toISOString()));
  const [head, ...rest] = basePushes();
  const w = world({ pushes: [head, ...between, ...rest] });
  await run(w);
  assert.deepEqual(w.writes().at(-1), { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("a lanes App push alone never clears the hold, even with both lanes passing", async () => {
  for (const pushes of [
    [push(APP_ACTOR, HEAD, "2026-10-18T11:00:00Z"), ...basePushes().slice(1)],
    [push(APP_ACTOR, HEAD, "2026-10-18T11:10:00Z"), ...basePushes()],
  ]) {
    await assertKept(world({ pushes }), "no trusted push alone moved the head off the held head");
  }
});

test("the hold stays when the head changes a review caller, a person spoke, or the App marked the PR since the label", async () => {
  await assertKept(world({ headFiles: [{ filename: ".github/workflows/pr-review-security-hosted.yml" }] }), "the head's lane runs prove nothing: it changes a review-lane workflow");
  await assertKept(world({ timeline: [...baseTimeline(), commented(OWNER, "Wait on this.", "2026-10-18T11:40:00Z")] }), "kyle-sexton commented or reviewed after needs-human went on");
  const escalation = commented(APP, "<!-- work-items:escalation lane=pr-merge kind=escalated -->\n<!-- babysit-merge-risk -->\nHeld.", "2026-10-18T11:40:00Z");
  await assertKept(world({ timeline: [...baseTimeline(), escalation] }), "a lanes App comment since needs-human went on carries a marker");
});

test("a person's review after the label keeps a stale review hold with merge.escalation-freeze-on-comment off, as ci-status's recheck would", async () => {
  const review = { id: 301, user: { login: OWNER.login, id: OWNER.id, type: "User" }, state: "COMMENTED", body: "Wait on this.", submitted_at: "2026-10-18T11:40:00Z" };
  await assertKept(world({ reviews: [review] }), "kyle-sexton commented or reviewed after needs-human went on");
});

const LISTING = JSON.parse(readFileSync(new URL("./fixtures/contents-listing.json", import.meta.url), "utf8"));
const COMMIT_SAMPLE = JSON.parse(readFileSync(new URL("./fixtures/commit-sample.json", import.meta.url), "utf8"));
const commitFile = (filename, extra = {}) => ({ ...COMMIT_SAMPLE.files[0], filename, ...extra });
const relisted = (changes) => LISTING.workflows.flatMap((entry) => (!(entry.name in changes) ? [entry] : changes[entry.name] === null ? [] : [{ ...entry, sha: changes[entry.name] }]));

test("past the compare API's 300-file list, the head's lane runs count when its review-lane workflows match at its merge base", async () => {
  const BASE = "3".repeat(40);
  const headFiles = [{ filename: "plugins/x/y.py" }, ...Array.from({ length: 299 }, (_, i) => ({ filename: `docs/${i}.md` }))];
  const cleared = world({ headFiles, mergeBase: BASE, listings: { [BASE]: LISTING.workflows, [HEAD]: relisted({ "pr-merge.yml": "d".repeat(40) }) } });
  await run(cleared);
  assert.deepEqual(cleared.writes().at(-1), { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined }, "an unchanged lane workflow lets the hold come off");
  await assertKept(
    world({ headFiles, mergeBase: BASE, listings: { [BASE]: LISTING.workflows, [HEAD]: relisted({ "pr-review-security-hosted.yml": "e".repeat(40) }) } }),
    "the head's lane runs prove nothing: it changes a review-lane workflow",
  );
  await assertKept(world({ headFiles }), "the head's lane runs prove nothing: it changes too many files");
});

test("pr-verify's credential stop keeps a stale review hold's label", async () => {
  const stop = (at) => commented(ACTIONS_BOT, "<!-- stop-reason lane=pr-verify reason=security -->\nReason: `security`", at);
  await assertKept(world({ timeline: [...baseTimeline(), stop("2026-10-18T11:40:00Z")] }), "pr-verify holds it for a credential, which a person lifts");
});

test("an incremental review by either lane keeps the hold: a finding at the held head may not have been looked at again", async () => {
  const lanes = baseLanes();
  const incremental = [completeNotice("claude-review", `scope=incremental since=${OLD}`)];
  await assertKept(world({ lanes: { ...lanes, "pr-review-hosted.yml": { ...lanes["pr-review-hosted.yml"], notes: incremental } } }), `claude-review reviewed only part of ${HEAD}`);
});

test("an open code-lane thread at CRITICAL keeps the hold, and so does an unrated one when the hold names the code lane", async () => {
  const codeAt = (severity) => thread(false, { __typename: "Bot", login: "github-actions" }, `${severity}\n\nA code finding.\n\nclaude-lane: claude-review`);
  await assertKept(world({ threads: [...baseThreads(), codeAt("severity: CRITICAL")] }), "1 unresolved claude-review finding\\(s\\) at CRITICAL or with no one readable severity");
  const important = world({ threads: [...baseThreads(), codeAt("severity: IMPORTANT")] });
  await run(important);
  assert.deepEqual(
    important.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
  const codeHold = commented(ACTIONS_BOT, `<!-- claude-lane-hold lane=claude-review sha=${OLD} criteria=critical-security -->\nHeld.\n\nclaude-lane: claude-review`, "2026-10-18T10:00:02Z");
  await assertKept(world({ timeline: [baseTimeline()[0], codeHold, summary()] }), "1 unresolved claude-review finding\\(s\\) at CRITICAL or with no one readable severity");
});

test("an open IMPORTANT security-lane thread no longer keeps the hold", async () => {
  const w = world({ threads: [...baseThreads(), securityThread("severity: IMPORTANT")] });
  const { code } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(w.writes().at(-1), { method: "DELETE", path: `/repos/${REPO}/issues/7/labels/needs-human`, body: undefined });
});

test("a hold written, or a head pushed, after the judgment keeps the label with no clear comment", async () => {
  const after = (later) => world({ later });
  for (const [w, why] of [
    [after({ timeline: [...baseTimeline(), hold(HEAD, "2026-10-18T11:50:00Z")] }), "a review lane wrote a hold since it was judged"],
    [after({ head: "f".repeat(40) }), `its head moved to ${"f".repeat(40)} since it was judged`],
    [after({ timeline: [...baseTimeline(), commented(ACTIONS_BOT, "<!-- stop-reason lane=pr-verify reason=security -->\nReason: `security`", "2026-10-18T11:50:00Z")] }), "pr-verify holds it for a credential"],
  ]) {
    const { code, log } = await run(w);
    assert.equal(code, 0);
    assert.deepEqual(w.writes(), []);
    assert.match(log, new RegExp(`#7 kept: ${why}`));
  }
});

test("a critical-security hold stays for a person when its lane left no CRITICAL inline finding at the held head", async () => {
  await assertKept(world({ threads: [securityThread("severity: SUGGESTION"), codeThread] }), `the critical-security hold at ${OLD} has no CRITICAL inline claude-security-review finding there`);
  await assertKept(
    world({ threads: [securityThread("severity: SUGGESTION"), securityThread("severity: CRITICAL", true, "plugins/x/y.py", "f".repeat(40)), codeThread] }),
    `the critical-security hold at ${OLD} has no CRITICAL inline claude-security-review finding there`,
  );
});

test("a critical-security hold stays when no push since the held head changed the held finding's file", async () => {
  await assertKept(world({ fixFiles: [{ filename: "plugins/x/other.py" }] }), `plugins/x/y.py, which holds a CRITICAL finding at ${OLD}, is unchanged since then`);
});

test("a critical-security hold stays when no push since the held head changed the held finding's lines", async () => {
  const elsewhere = "@@ -40,3 +40,3 @@\n x = 1\n-# old note\n+# new note\n y = 2";
  const files = [{ filename: "plugins/x/y.py", patch: elsewhere }];
  const why = `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`;
  await assertKept(world({ heldCompare: { ...baseHeldCompare(), files } }), why);
  await assertKept(world({ heldCompare: { ...baseHeldCompare(), files: [{ filename: "plugins/x/y.py" }] } }), why);
  const fileLevel = [securityThread("severity: SUGGESTION"), securityThread("severity: CRITICAL", true, "plugins/x/y.py", OLD, null), codeThread];
  await assertKept(world({ threads: fileLevel }), why);
});

test("the hold stays when only merges moved the head off the held head, or the compare does not read whole", async () => {
  const merge = { sha: HEAD, parents: [{ sha: OLD }, { sha: MAIN }] };
  await assertKept(world({ heldCompare: { ...baseHeldCompare(), commits: [merge] } }), `no commit of the pull request's own but merges moved the head off ${OLD}`);
  await assertKept(world({ heldCompare: { ...baseHeldCompare(), total_commits: 2 } }), `the commits from ${OLD} or main to ${HEAD} did not read whole`);
});

test("an Update branch that brings in main's commits, even ones changing the held file, lifts no hold", async () => {
  const mainCommit = { sha: "9".repeat(40), parents: [{ sha: MAIN }] };
  const merge = { sha: HEAD, parents: [{ sha: OLD }, { sha: mainCommit.sha }] };
  const heldCompare = { total_commits: 2, commits: [mainCommit, merge] };
  const ownCompare = { total_commits: 2, commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, merge] };
  await assertKept(world({ heldCompare, ownCompare }), `no commit of the pull request's own but merges moved the head off ${OLD}`);
  const gate = commented(ACTIONS_BOT, `<!-- claude-lane-hold lane=claude-security-review sha=${OLD} criteria=trust-gate -->\nHeld.\n\nclaude-lane: claude-security-review`, "2026-10-18T10:00:02Z");
  await assertKept(world({ heldCompare, ownCompare, timeline: [baseTimeline()[0], gate, summary()] }), `no commit of the pull request's own but merges moved the head off ${OLD}`);
});

test("a hold other than critical-security needs no inline finding at the held head", async () => {
  const gate = commented(ACTIONS_BOT, `<!-- claude-lane-hold lane=claude-security-review sha=${OLD} criteria=trust-gate -->\nHeld.\n\nclaude-lane: claude-security-review`, "2026-10-18T10:00:02Z");
  const w = world({ timeline: [baseTimeline()[0], gate, summary()], threads: [securityThread("severity: SUGGESTION"), codeThread] });
  await run(w);
  assert.deepEqual(
    w.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
});

const RUN_ID = 4242;
const boundCritical = (id) => {
  const body = bound("A finding.\n\nseverity: CRITICAL", { run: RUN_ID, sha: HEAD, lane: "claude-security-review" });
  const node = thread(false, { __typename: "Bot", login: "github-actions" }, body);
  node.comments.nodes[0].databaseId = id;
  return { node, body };
};
const entry = (body, id) => recordEntry(body, { lane: "claude-security-review", head: HEAD, id });
const criticalKept = "1 unresolved claude-security-review finding\\(s\\) at CRITICAL or with no one readable severity";

test("a bound security thread its run recorded counts, its severity read above the binding", async () => {
  const { node, body } = boundCritical(31);
  const actions = fakeActions({ [RUN_ID]: laneRun([entry(body, 31)], { lane: "claude-security-review", head_sha: HEAD }) });
  const w = world({ threads: [...baseThreads(), node] });
  const { code, log } = await run(w, actions);
  assert.equal(code, 0);
  assert.deepEqual(w.writes(), []);
  assert.match(log, new RegExp(`#7 kept: ${criticalKept}`));
  assert.deepEqual(actions.calls.filter(([kind]) => kind === "run"), [["run", String(RUN_ID)]]);
});

test("a bound security thread its run's re-run attempt recorded counts", async () => {
  const { node, body } = boundCritical(31);
  const actions = fakeActions({ [RUN_ID]: laneRun([entry(body, 31)], { lane: "claude-security-review", attempt: 2, head_sha: HEAD }) });
  const w = world({ threads: [...baseThreads(), node] });
  const { log } = await run(w, actions);
  assert.match(log, new RegExp(`#7 kept: ${criticalKept}`));
});

test("a bound thread no record lists, or whose run is another workflow, is no lane's: the hold comes off", async () => {
  const { node, body } = boundCritical(31);
  for (const runs of [
    { [RUN_ID]: laneRun([entry(body, 99)], { lane: "claude-security-review" }) },
    { [RUN_ID]: { ...laneRun([entry(body, 31)], { lane: "claude-security-review", head_sha: HEAD }), path: ".github/workflows/other.yml" } },
  ]) {
    const w = world({ threads: [...baseThreads(), node] });
    await run(w, fakeActions(runs));
    assert.deepEqual(
      w.writes().map(({ method }) => method),
      ["POST", "DELETE"],
    );
  }
});

test("a bound thread whose run does not read keeps the label and fails the run", async () => {
  const { node } = boundCritical(31);
  const w = world({ threads: [...baseThreads(), node] });
  const { code } = await run(w, fakeActions({}));
  assert.equal(code, 1);
  assert.deepEqual(w.writes(), []);
});

test("legacy threads with no binding read no run", async () => {
  const actions = fakeActions({});
  const w = world();
  await run(w, actions);
  assert.deepEqual(actions.calls, []);
  assert.equal(w.writes().at(-1).method, "DELETE");
});

test("stale-hold clearing paginates compare commits past 250 commits", async () => {
  const earlier = chain(258, MAIN);
  const lastEarlier = earlier.at(-1).sha;
  const all = [...earlier, { sha: OLD, parents: [{ sha: lastEarlier }] }, { sha: HEAD, parents: [{ sha: OLD }] }];
  const pages = [0, 100, 200].map((offset) => ({ total_commits: all.length, commits: all.slice(offset, offset + 100) }));
  const w = world({ ownCompare: { pages } });
  const { code } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(
    w.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
  assert.equal(
    w.calls.filter((call) => call.path.startsWith(`/repos/${REPO}/compare/main...${HEAD}?per_page=100&page=`)).length,
    3,
  );
});

test("stale critical-security hold clears past 300 commit files and 300 compare files, up to GitHub's 3,000-file cap", async () => {
  const extraFiles = Array.from({ length: 349 }, (_, index) => commitFile(`docs/f-${index}.md`));
  const fixFiles = [...extraFiles, commitFile("plugins/x/y.py", { status: "modified" })];
  const heldFiles = LISTED.files;
  const targetDiff = `diff --git a/plugins/x/y.py b/plugins/x/y.py\nindex 1111111..2222222 100644\n--- a/plugins/x/y.py\n+++ b/plugins/x/y.py\n${FIX_PATCH}\n`;
  const w = world({
    fixFiles,
    heldCompare: { total_commits: 1, commits: [{ sha: HEAD, parents: [{ sha: OLD }] }], files: heldFiles },
    heldDiff: `${DIFF_TEXT}${targetDiff}`,
  });
  const { code } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(
    w.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
  assert.deepEqual(
    w.calls.filter((call) => call.path.startsWith(`/repos/${REPO}/commits/${HEAD}?per_page=100&page=`)).map((call) => call.path),
    [`/repos/${REPO}/commits/${HEAD}?per_page=100&page=4`],
  );
  assert.equal(
    w.calls.filter((call) => call.path === `/repos/${REPO}/compare/${OLD}...${HEAD}` && call.headers?.Accept === DIFF).length,
    1,
  );

  const untouchedDiff = `diff --git a/plugins/x/y.py b/plugins/x/y.py\nindex 1111111..2222222 100644\n--- a/plugins/x/y.py\n+++ b/plugins/x/y.py\n@@ -40,3 +40,3 @@\n x = 1\n-# old note\n+# new note\n y = 2\n`;
  await assertKept(
    world({
      fixFiles,
      heldCompare: { total_commits: 1, commits: [{ sha: HEAD, parents: [{ sha: OLD }] }], files: heldFiles },
      heldDiff: `${DIFF_TEXT}${untouchedDiff}`,
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  await assertKept(
    world({
      fixFiles,
      heldCompare: { total_commits: 1, commits: [{ sha: HEAD, parents: [{ sha: OLD }] }], files: heldFiles },
      heldDiff: null,
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const capped = Array.from({ length: 3000 }, (_, index) => commitFile(`docs/f-${index}.md`));
  await assertKept(world({ fixFiles: capped }), `the files of ${HEAD} did not read whole`);
});

test("a <300-file compare whose listed file omits patch falls back to the diff and clears the hold", async () => {
  const targetDiff = `diff --git a/plugins/x/y.py b/plugins/x/y.py\nindex 1111111..2222222 100644\n--- a/plugins/x/y.py\n+++ b/plugins/x/y.py\n${FIX_PATCH}\n`;
  const w = world({
    heldCompare: { ...baseHeldCompare(), files: [{ filename: "plugins/x/y.py", status: "modified" }] },
    heldDiff: targetDiff,
  });
  const { code } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(
    w.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
  assert.equal(
    w.calls.filter((call) => call.path === `/repos/${REPO}/compare/${OLD}...${HEAD}` && call.headers?.Accept === DIFF).length,
    1,
  );
});

test("a fix that renames the held file still matches the held finding's previous_filename, while a copy never clears the hold", async () => {
  const renamed = { filename: "plugins/x/y_renamed.py", previous_filename: "plugins/x/y.py", status: "renamed", patch: FIX_PATCH };
  const w = world({
    fixFiles: [commitFile("plugins/x/y_renamed.py", { previous_filename: "plugins/x/y.py", status: "renamed" })],
    heldCompare: { ...baseHeldCompare(), files: [renamed] },
  });
  const { code } = await run(w);
  assert.equal(code, 0);
  assert.deepEqual(
    w.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );

  const copied = { filename: "plugins/x/y_copy.py", previous_filename: "plugins/x/y.py", status: "copied", patch: FIX_PATCH };
  await assertKept(
    world({
      fixFiles: [commitFile("plugins/x/y_copy.py", { previous_filename: "plugins/x/y.py", status: "copied" })],
      heldCompare: { ...baseHeldCompare(), files: [copied] },
    }),
    `plugins/x/y.py, which holds a CRITICAL finding at ${OLD}, is unchanged since then`,
  );

  const untouched = "@@ -40,3 +40,3 @@\n x = 1\n-# old note\n+# new note\n y = 2";
  await assertKept(
    world({
      fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/y_copy.py", { previous_filename: "plugins/x/y.py", status: "copied" })],
      heldCompare: { ...baseHeldCompare(), files: [copied, { filename: "plugins/x/y.py", status: "modified", patch: untouched }] },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const movedAway = { filename: "plugins/x/z.py", previous_filename: "plugins/x/y.py", status: "renamed", patch: untouched };
  const replacedFromOther = { filename: "plugins/x/y.py", previous_filename: "plugins/x/w.py", status: "renamed", patch: FIX_PATCH };
  await assertKept(
    world({
      fixFiles: [
        commitFile("plugins/x/z.py", { previous_filename: "plugins/x/y.py", status: "renamed" }),
        commitFile("plugins/x/y.py", { previous_filename: "plugins/x/w.py", status: "renamed" }),
      ],
      heldCompare: { ...baseHeldCompare(), files: [replacedFromOther, movedAway] },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const rewritePatch = "@@ -10,5 +10,5 @@ def f():\n     a = 1\n     b = 2\n-    run(user_input)\n+    helper()\n     c = 3\n     d = 4";
  const movedAsAddedPatch = "@@ -0,0 +1,5 @@\n+def f():\n+    a = 1\n+    b = 2\n+    run(user_input)\n+    c = 3";
  await assertKept(
    world({
      fixFiles: [
        commitFile("plugins/x/y.py", { status: "modified" }),
        commitFile("plugins/x/z.py", { status: "added" }),
        commitFile("plugins/x/w.py", { status: "removed" }),
      ],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: "plugins/x/y.py", status: "modified", patch: rewritePatch },
          { filename: "plugins/x/z.py", status: "added", patch: movedAsAddedPatch },
          { filename: "plugins/x/w.py", status: "removed" },
        ],
      },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const blockRemoved = "@@ -10,5 +10,5 @@ def f():\n-    stmt_one(alpha)\n-    stmt_two(beta)\n-    run(user_input)\n+    helper()\n     c = 3\n     d = 4";
  const movedSlightlyTweaked = "@@ -1,3 +1,5 @@\n+def moved_helper():\n+    stmt_one(alpha)\n+    stmt_two(gamma)\n+    run(user_input)\n";
  await assertKept(
    world({
      fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/helper.py", { status: "modified" })],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: "plugins/x/y.py", status: "modified", patch: blockRemoved },
          { filename: "plugins/x/helper.py", status: "modified", patch: movedSlightlyTweaked },
        ],
      },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const movedWithinSameFile = `${rewritePatch}\n@@ -40,2 +40,5 @@ def moved_within():\n     x = 1\n+    run(user_input)\n     y = 2`;
  await assertKept(
    world({
      heldCompare: {
        ...baseHeldCompare(),
        files: [{ filename: "plugins/x/y.py", status: "modified", patch: movedWithinSameFile }],
      },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const withTestFile = world({
    fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/test_y.py", { status: "added" })],
    heldCompare: {
      ...baseHeldCompare(),
      files: [
        { filename: "plugins/x/y.py", status: "modified", patch: FIX_PATCH },
        { filename: "plugins/x/test_y.py", status: "added", patch: "@@ -0,0 +1,2 @@\n+def test_blocks():\n+    assert_rejected('run(user_input)')" },
      ],
    },
  });
  const testClear = await run(withTestFile);
  assert.equal(testClear.code, 0);
  assert.deepEqual(
    withTestFile.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );

  const plusPlusPatch = "@@ -8,6 +8,8 @@\n a = 1\n+++ b\n+++ c\n b = 2\n c = 3\n-    run(user_input)\n+    run(quote(user_input))\n d = 4";
  assert.equal(patchTouches(plusPlusPatch, [11, 11]), true);
  assert.equal(patchTouches(plusPlusPatch, [13, 13]), false);

  await assertKept(
    world({
      fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/z.py", { status: "added" })],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: "plugins/x/y.py", status: "modified", patch: "@@ -12,1 +12,1 @@\n-    eval(q)\n+    pass" },
          { filename: "plugins/x/z.py", status: "added", patch: "@@ -0,0 +1,2 @@\n+def moved_eval(q):\n+    eval(q)" },
        ],
      },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  for (const [path, otherPath, finding, patch, otherPatch] of [
    [
      "plugins/x/y.py",
      "plugins/x/other.py",
      heldFinding(),
      "@@ -11,3 +11,3 @@\n     x = 1\n-    return\n+    raise ValueError('bad')\n     pass",
      "@@ -1,1 +1,2 @@\n+    return\n+    pass",
    ],
    [
      "plugins/x/y.py",
      "plugins/x/other.py",
      {
        ...heldFinding(),
        comments: {
          nodes: [{ ...heldFinding().comments.nodes[0], originalStartLine: 11, originalLine: 12 }],
        },
      },
      "@@ -10,4 +10,3 @@\n     x = 1\n-    eval(q)\n-    return\n+    raise ValueError('bad')\n     pass",
      "@@ -1,1 +1,2 @@\n+    return\n+    pass",
    ],
    [
      "plugins/x/run.mjs",
      "plugins/x/other.mjs",
      securityThread("severity: CRITICAL", true, "plugins/x/run.mjs", OLD),
      "@@ -11,3 +11,3 @@\n   const x = 1;\n-  return; // early exit\n+  throw new Error('bad');\n   }",
      "@@ -1,1 +1,3 @@\n+  return; // early exit\n+  } else {\n+  break;",
    ],
    [
      "plugins/x/run.mjs",
      "plugins/x/other.mjs",
      securityThread("severity: CRITICAL", true, "plugins/x/run.mjs", OLD),
      "@@ -11,3 +11,3 @@\n   if (ok) {\n-  } else {\n+  } else if (safe) {\n   }",
      "@@ -1,1 +1,2 @@\n+  } else {\n+  continue;",
    ],
  ]) {
    const shortKeywordFix = world({
      threads: [securityThread("severity: SUGGESTION"), finding, codeThread],
      headFiles: [{ filename: path }],
      fixFiles: [commitFile(path, { status: "modified" }), commitFile(otherPath, { status: "modified" })],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: path, status: "modified", patch },
          { filename: otherPath, status: "modified", patch: otherPatch },
        ],
      },
    });
    const shortRes = await run(shortKeywordFix);
    assert.equal(shortRes.code, 0);
    assert.deepEqual(
      shortKeywordFix.writes().map(({ method }) => method),
      ["POST", "DELETE"],
    );
  }

  for (const shortDanger of ["curl|sh", "set -x"]) {
    await assertKept(
      world({
        fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/z.py", { status: "added" })],
        heldCompare: {
          ...baseHeldCompare(),
          files: [
            { filename: "plugins/x/y.py", status: "modified", patch: `@@ -12,1 +12,1 @@\n-    ${shortDanger}\n+    echo safe` },
            { filename: "plugins/x/z.py", status: "added", patch: `@@ -0,0 +1,2 @@\n+#!/bin/sh\n+    ${shortDanger}` },
          ],
        },
      }),
      `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
    );
  }

  for (const dangerousLine of ["else /* a */ exec(cmd) /* b */", "return /* x */ eval(q) /* y */", "return #priv in obj;"]) {
    await assertKept(
      world({
        threads: [securityThread("severity: SUGGESTION"), securityThread("severity: CRITICAL", true, "plugins/x/run.mjs", OLD), codeThread],
        headFiles: [{ filename: "plugins/x/run.mjs" }],
        fixFiles: [commitFile("plugins/x/run.mjs", { status: "modified" }), commitFile("plugins/x/other.mjs", { status: "modified" })],
        heldCompare: {
          ...baseHeldCompare(),
          files: [
            { filename: "plugins/x/run.mjs", status: "modified", patch: `@@ -12,1 +12,1 @@\n-  ${dangerousLine}\n+  throw new Error('bad');` },
            { filename: "plugins/x/other.mjs", status: "modified", patch: `@@ -1,1 +1,1 @@\n+  ${dangerousLine}` },
          ],
        },
      }),
      `the lines of plugins/x/run.mjs that hold a CRITICAL finding at ${OLD} are unchanged since then`,
    );
  }

  for (const braceComment of ["} // end if", "}); // end describe"]) {
    await assertKept(
      world({
        threads: [
          securityThread("severity: SUGGESTION"),
          {
            ...heldFinding(),
            comments: {
              nodes: [{ ...heldFinding().comments.nodes[0], originalStartLine: 11, originalLine: 12 }],
            },
          },
          codeThread,
        ],
        fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/helper.py", { status: "modified" })],
        heldCompare: {
          ...baseHeldCompare(),
          files: [
            { filename: "plugins/x/y.py", status: "modified", patch: `@@ -10,4 +10,3 @@\n     x = 1\n-    eval(q)\n-    ${braceComment}\n+    raise ValueError('bad')\n     pass` },
            { filename: "plugins/x/helper.py", status: "modified", patch: "@@ -1,1 +1,2 @@\n+def moved():\n+    eval(q)" },
          ],
        },
      }),
      `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
    );
  }

  await assertKept(
    world({
      fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/config.py", { status: "added" })],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: "plugins/x/y.py", status: "modified", patch: "@@ -12,1 +12,1 @@\n-    # SECRET=placeholder_value\n+    # redacted" },
          { filename: "plugins/x/config.py", status: "added", patch: "@@ -0,0 +1,2 @@\n+CONFIG = 1\n+# SECRET=placeholder_value" },
        ],
      },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  for (const commentPair of [
    ["# explanation comment", "#explanation-comment"],
    ["#TODO(alice): sanitize input", "#FIXME(bob): validate q"],
    ["#e.g. use foo", "#Why?"],
    ["#WARNING!", "#loop in order"],
  ]) {
    await assertKept(
      world({
        threads: [
          securityThread("severity: SUGGESTION"),
          {
            ...heldFinding(),
            comments: {
              nodes: [{ ...heldFinding().comments.nodes[0], originalStartLine: 11, originalLine: 13 }],
            },
          },
          codeThread,
        ],
        fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/helper.py", { status: "modified" })],
        heldCompare: {
          ...baseHeldCompare(),
          files: [
            {
              filename: "plugins/x/y.py",
              status: "modified",
              patch: `@@ -10,5 +10,3 @@\n     x = 1\n-    eval(q)\n-    ${commentPair[0]}\n-    ${commentPair[1]}\n+    raise ValueError('bad')\n     pass`,
            },
            { filename: "plugins/x/helper.py", status: "modified", patch: "@@ -1,1 +1,2 @@\n+def moved():\n+    eval(q)" },
          ],
        },
      }),
      `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
    );
  }

  for (const [hashCodeLine, ext] of [
    ["#apiKey = 'demo_placeholder';", "mjs"],
    ["#apiKey: string = 'demo_placeholder';", "ts"],
    ["#parse<T>(x) {", "ts"],
    ["#apiCache", "ts"],
  ]) {
    await assertKept(
      world({
        threads: [
          securityThread("severity: SUGGESTION"),
          {
            ...securityThread("severity: CRITICAL", true, `plugins/x/run.${ext}`, OLD),
            comments: {
              nodes: [{ ...securityThread("severity: CRITICAL", true, `plugins/x/run.${ext}`, OLD).comments.nodes[0], originalStartLine: 11, originalLine: 12 }],
            },
          },
          codeThread,
        ],
        headFiles: [{ filename: `plugins/x/run.${ext}` }],
        fixFiles: [commitFile(`plugins/x/run.${ext}`, { status: "modified" }), commitFile(`plugins/x/other.${ext}`, { status: "modified" })],
        heldCompare: {
          ...baseHeldCompare(),
          files: [
            { filename: `plugins/x/run.${ext}`, status: "modified", patch: `@@ -10,4 +10,3 @@\n class Client {\n-  ${hashCodeLine}\n-  this.ready = true;\n+  ready = false;\n }` },
            { filename: `plugins/x/other.${ext}`, status: "modified", patch: `@@ -1,1 +1,2 @@\n+class Alt {\n+  ${hashCodeLine}` },
          ],
        },
      }),
      `the lines of plugins/x/run.${ext} that hold a CRITICAL finding at ${OLD} are unchanged since then`,
    );
  }

  await assertKept(
    world({
      threads: [securityThread("severity: SUGGESTION"), securityThread("severity: CRITICAL", true, "plugins/x/run.ts", OLD), codeThread],
      headFiles: [{ filename: "plugins/x/run.ts" }],
      fixFiles: [commitFile("plugins/x/run.ts", { status: "modified" }), commitFile("plugins/x/other.ts", { status: "modified" })],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: "plugins/x/run.ts", status: "modified", patch: "@@ -11,3 +11,3 @@\n class Client {\n-  #cache\n+  ready = false;\n }" },
          { filename: "plugins/x/other.ts", status: "modified", patch: "@@ -1,1 +1,2 @@\n+class Alt {\n+  #cache" },
        ],
      },
    }),
    `the lines of plugins/x/run.ts that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  await assertKept(
    world({
      threads: [
        securityThread("severity: SUGGESTION"),
        {
          ...heldFinding(),
          comments: {
            nodes: [{ ...heldFinding().comments.nodes[0], originalStartLine: 10, originalLine: 12 }],
          },
        },
        codeThread,
      ],
      fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/helper.py", { status: "modified" })],
      heldCompare: {
        ...baseHeldCompare(),
        files: [
          { filename: "plugins/x/y.py", status: "modified", patch: "@@ -10,4 +10,2 @@\n-    eval(user_query)\n-    x = 1\n-    y = 2\n+    return None\n     pass" },
          { filename: "plugins/x/helper.py", status: "modified", patch: "@@ -1,1 +1,2 @@\n+def moved():\n+    eval(user_query)" },
        ],
      },
    }),
    `the lines of plugins/x/y.py that hold a CRITICAL finding at ${OLD} are unchanged since then`,
  );

  const shortIgnoredWhenLongPresent = world({
    threads: [
      securityThread("severity: SUGGESTION"),
      {
        ...heldFinding(),
        comments: {
          nodes: [{ ...heldFinding().comments.nodes[0], originalStartLine: 11, originalLine: 12 }],
        },
      },
      codeThread,
    ],
    fixFiles: [commitFile("plugins/x/y.py", { status: "modified" }), commitFile("plugins/x/other.py", { status: "modified" })],
    heldCompare: {
      ...baseHeldCompare(),
      files: [
        { filename: "plugins/x/y.py", status: "modified", patch: "@@ -10,4 +10,2 @@\n     z = 0\n-    eval(user_query)\n-    x = 1\n+    raise ValueError('bad')\n     pass" },
        { filename: "plugins/x/other.py", status: "modified", patch: "@@ -1,1 +1,2 @@\n+def unrelated():\n+    x = 1" },
      ],
    },
  });
  const shortIgnoredRes = await run(shortIgnoredWhenLongPresent);
  assert.equal(shortIgnoredRes.code, 0);
  assert.deepEqual(
    shortIgnoredWhenLongPresent.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );

  const guardAddedOnly = world({
    heldCompare: {
      ...baseHeldCompare(),
      files: [
        { filename: "plugins/x/y.py", status: "modified", patch: "@@ -11,3 +11,4 @@\n     a = 1\n     run(user_input)\n+    validate(user_input)\n     c = 3" },
      ],
    },
  });
  const guardRes = await run(guardAddedOnly);
  assert.equal(guardRes.code, 0);
  assert.deepEqual(
    guardAddedOnly.writes().map(({ method }) => method),
    ["POST", "DELETE"],
  );
});
