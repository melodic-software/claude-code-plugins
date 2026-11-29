import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";

import { EVAL_GATED_LABEL as REPORT_OUTCOME_EVAL_GATED_LABEL, evalHoldComment as laneHoldComment, personHoldComment } from "../work-resolve-issue/report-outcome.mjs";
import {
  CANNOT_START_CAUSES,
  CANNOT_START_JOB,
  cannotStartCause,
  cannotStartMarker,
  citedRun,
  COMPARE_RUN_PAGES,
  COMPARE_RUNS_LIST,
  decide,
  EVAL_GATED_LABEL,
  evalGatedIssue,
  evalPlugins,
  holdDecision,
  LABEL,
  main,
  markers,
  mayRelease,
  onDefaultBranch,
  OWN_LABEL_WINDOW_MS,
  ownLines,
  readAffected,
  RELEASES_PER_RUN,
  splitCoverage,
  splitMarker,
  gradedCases,
  VERDICT_JOB,
  verdictFailed,
  runVouches,
} from "./release-eval-hold.mjs";

const REPO = "melodic-software/claude-code-plugins";
const PERSON = { login: "kyle-sexton", id: 153232337, type: "User" };
const STRANGER = { login: "someone", id: 42, type: "User" };
const APP = { login: "melodic-automation-lanes[bot]", id: 337595936, type: "Bot" };
const HEAD = "b".repeat(40);
const OLD = "c".repeat(40);
const LABELED_AT = "2026-11-06T10:00:00Z";
const HUMANS = new Set([PERSON.id]);

const holdLine = (reason) => `<!-- pr-hold reason=${reason} -->`;
const recordLine = (head) => `<!-- eval-pair verdict=no-loss validity=VALID head=${head} -->`;

let nextId = 100;
const comment = (body, { user = PERSON, at = "2026-11-06T11:00:00Z", app = null } = {}) => ({
  id: nextId++,
  html_url: `https://github.com/${REPO}/pull/7#issuecomment-${nextId}`,
  user,
  author_association: user === PERSON ? "OWNER" : "NONE",
  performed_via_github_app: app,
  created_at: at,
  body,
});

const SKILL_FILE = { filename: "plugins/alpha/skills/x/SKILL.md" };
const pull = ({ labels = [LABEL], head = HEAD, body = "Closes #1", user = APP, changedFiles = 1 } = {}) => ({
  number: 7,
  user,
  state: "open",
  head: { sha: head },
  base: { repo: { default_branch: "main" } },
  body,
  changed_files: changedFiles,
  labels: labels.map((name) => ({ name })),
});

const CAPTURED_LABEL_EVENT = JSON.parse(readFileSync(new URL("./fixtures/release-eval-hold-labeled-event.json", import.meta.url), "utf8"));
const labeledBy = (actor, created_at = LABELED_AT) => ({
  ...CAPTURED_LABEL_EVENT,
  actor: actor === PERSON ? CAPTURED_LABEL_EVENT.actor : actor,
  performed_via_github_app: actor === APP ? { id: 1, slug: "lanes" } : CAPTURED_LABEL_EVENT.performed_via_github_app,
  created_at,
});

test("the captured labeled event is a person's do-not-merge label, the shape labeledBy builds on", () => {
  assert.deepEqual(CAPTURED_LABEL_EVENT.actor, PERSON);
  assert.equal(CAPTURED_LABEL_EVENT.event, "labeled");
  assert.equal(CAPTURED_LABEL_EVENT.label.name, LABEL);
  assert.equal(CAPTURED_LABEL_EVENT.performed_via_github_app, null);
  assert.equal(decide({ pull: pull(), comments: [holdComment("2026-11-28T04:23:12Z"), recordComment(HEAD, { at: "2026-11-28T05:00:00Z" })], events: [CAPTURED_LABEL_EVENT], humans: HUMANS }).release, true);
});
const events = [labeledBy(PERSON)];
const appEvents = [labeledBy(APP)];
const holdComment = (at = "2026-11-06T10:01:00Z") => comment(`Held for eval.\n${holdLine("eval")}`, { at });
const recordComment = (head = HEAD, options = {}) => comment(`Paired eval: no loss.\n\n${recordLine(head)}\n`, options);

const run = (overrides = {}) =>
  decide({ pull: pull(), comments: [holdComment(), recordComment()], events, humans: HUMANS, ...overrides });

test("a listed human's VALID no-loss record at the current head releases an eval hold", () => {
  const result = run();
  assert.equal(result.release, true);
  assert.equal(result.head, HEAD);
});

test("a record for another head keeps the hold", () => {
  assert.deepEqual(run({ comments: [holdComment(), recordComment(OLD)] }), { release: false, reason: "record-head-mismatch" });
});

test("the newest record decides: a later record for an older head keeps the hold", () => {
  const comments = [holdComment(), recordComment(HEAD, { at: "2026-11-06T11:00:00Z" }), recordComment(OLD, { at: "2026-11-06T12:00:00Z" })];
  assert.equal(run({ comments }).reason, "record-head-mismatch");
});

test("a record from an account not on the list releases nothing", () => {
  assert.equal(run({ comments: [holdComment(), recordComment(HEAD, { user: STRANGER })] }).reason, "no-record");
});

test("a record posted through an App releases nothing", () => {
  assert.equal(run({ comments: [holdComment(), recordComment(HEAD, { app: { id: 1, slug: "some-app" } })] }).reason, "no-record");
});

test("a quoted or fenced record line releases nothing", () => {
  const quoted = comment(`> ${recordLine(HEAD)}`);
  const fenced = comment(`\`\`\`\n${recordLine(HEAD)}\n\`\`\``);
  const tilde = comment(`~~~md\n${recordLine(HEAD)}\n~~~`);
  for (const record of [quoted, fenced, tilde]) {
    assert.equal(run({ comments: [holdComment(), record] }).reason, "no-record");
  }
});

test("a record line with text around it on the same line releases nothing", () => {
  assert.equal(run({ comments: [holdComment(), comment(`see ${recordLine(HEAD)}`)] }).reason, "no-record");
});

test("a hold whose recorded reason is not eval is kept", () => {
  const superseded = comment(holdLine("superseded"), { at: "2026-11-06T10:01:00Z" });
  assert.equal(run({ comments: [superseded, recordComment()] }).reason, "hold-reason-superseded");
});

test("an eval reason beside any other reason since the label keeps the hold", () => {
  const other = comment(holdLine("r17-replacement"), { at: "2026-11-06T10:02:00Z" });
  assert.equal(run({ comments: [holdComment(), other, recordComment()] }).reason, "hold-reason-r17-replacement");
});

test("a hold line in any other shape keeps the hold", () => {
  const extra = comment("<!-- pr-hold reason=superseded by=#13440 -->", { at: "2026-11-06T10:02:00Z" });
  assert.equal(run({ comments: [holdComment(), extra, recordComment()] }).reason, "hold-reason-unknown");
});

test("a hold line any account posted counts: an App's other reason keeps the hold", () => {
  const app = comment(holdLine("superseded"), { user: APP, at: "2026-11-06T10:02:00Z", app: { id: 1, slug: "lanes" } });
  assert.equal(run({ comments: [holdComment(), app, recordComment()] }).reason, "hold-reason-superseded");
  const strangerEval = comment(holdLine("eval"), { user: STRANGER, at: "2026-11-06T10:02:00Z" });
  assert.equal(run({ comments: [strangerEval, recordComment()] }).reason, "hold-reason-unlisted-author");
});

test("the lanes App's eval hold line is a hold reason; the record is still a listed human's", () => {
  const app = comment(`Held for the eval.\n\n${holdLine("eval")}`, { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
  assert.equal(run({ comments: [app, recordComment()], events: appEvents }).release, true);
  const appRecord = comment(recordLine(HEAD), { user: APP, app: { id: 1, slug: "lanes" } });
  assert.equal(run({ comments: [app, appRecord], events: appEvents }).reason, "no-record");
  const imposter = comment(holdLine("eval"), { user: { ...APP, login: "other[bot]" }, at: "2026-11-06T10:01:00Z" });
  assert.equal(run({ comments: [imposter, recordComment()] }).reason, "hold-reason-unlisted-author");
});

test("a hold with no recorded reason is kept", () => {
  assert.equal(run({ comments: [recordComment()] }).reason, "no-hold-reason");
});

test("only reasons and records since the newest label event count", () => {
  const relabeled = [...events, labeledBy(PERSON, "2026-11-06T12:00:00Z")];
  assert.equal(run({ events: relabeled }).reason, "no-hold-reason");
  const newHold = comment(holdLine("eval"), { at: "2026-11-06T12:01:00Z" });
  assert.equal(run({ events: relabeled, comments: [holdComment(), recordComment(), newHold] }).reason, "no-record");
});

test("a pull request without the label is left alone", () => {
  assert.deepEqual(run({ pull: pull({ labels: [] }) }), { release: false, reason: "no-label" });
});

test("body hold phrases and a member's comment keep nothing; only the hold reason line does", () => {
  assert.equal(run({ pull: pull({ body: "Closes #1\n\nHold: waiting on the desk" }) }).release, true);
  const veto = comment(`Paired eval: no loss, but do not merge yet.\n${recordLine(HEAD)}`);
  assert.equal(run({ comments: [holdComment(), veto] }).release, true);
  const other = comment(holdLine("superseded"), { at: "2026-11-06T10:02:00Z" });
  assert.equal(run({ comments: [holdComment(), recordComment(), other] }).reason, "hold-reason-superseded");
});

test("ownLines drops fenced and quoted lines and keeps the rest", () => {
  assert.deepEqual([...ownLines("a\n```\nb\n```\n> c\nd")], ["a", "d"]);
});

const TRUSTED_DIR = mkdtempSync(join(tmpdir(), "release-eval-hold-"));
after(() => rmSync(TRUSTED_DIR, { recursive: true, force: true }));
const TRUSTED = join(TRUSTED_DIR, "trusted-actors.json");
writeFileSync(
  TRUSTED,
  JSON.stringify({
    version: 1,
    actors: [
      { id: PERSON.id, login: PERSON.login, kind: "human" },
      { id: APP.id, login: APP.login, kind: "bot" },
    ],
  }),
);

let outputs = 0;
const outputFile = () => {
  const path = join(TRUSTED_DIR, `output-${outputs++}`);
  writeFileSync(path, "");
  return path;
};

const TIP = "9".repeat(40);
const RAN = { total_count: 2, jobs: [
  { name: "Compare Prepare", status: "completed", conclusion: "success" },
  { name: "Compare Record", status: "completed", conclusion: "success" },
] };
function fakeGitHub(pulls, { failDelete = [], open = [], labeled = Object.keys(pulls), runs = {}, jobs = {}, compareStatus = "ahead", tip = TIP, listed = [], timeline = events } = {}) {
  const calls = [];
  const github = async (method, path, body) => {
    calls.push({ method, path, body });
    if (method === "GET" && path.startsWith(`/repos/${REPO}${COMPARE_RUNS_LIST}&page=`)) {
      if (listed === null) throw new Error("HTTP 502");
      const page = Number(path.slice(`/repos/${REPO}${COMPARE_RUNS_LIST}&page=`.length));
      return { total_count: listed.length, workflow_runs: listed.slice((page - 1) * 100, page * 100) };
    }
    const jobsPath = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)\/jobs\?/.exec(path);
    if (method === "GET" && jobsPath) {
      if (!(jobsPath[1] in runs) && !(listed ?? []).some((run) => String(run.id) === jobsPath[1])) throw new Error("HTTP 404");
      return jobs[jobsPath[1]] ?? RAN;
    }
    if (method === "GET" && path === `/repos/${REPO}/git/ref/heads/main`) {
      if (tip === null) throw new Error("HTTP 404");
      return { ref: "refs/heads/main", object: { sha: tip } };
    }
    if (method === "GET" && new RegExp(`^/repos/[^/]+/[^/]+/compare/[0-9a-f]{40}\\.\\.\\.${TIP}$`).test(path)) {
      return { status: compareStatus };
    }
    const runPath = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)$/.exec(path);
    if (method === "GET" && runPath) {
      if (!(runPath[1] in runs)) throw new Error("HTTP 404");
      return runs[runPath[1]];
    }
    if (method === "POST" && path === "/graphql") {
      return { data: { repository: { pullRequests: { pageInfo: { hasNextPage: false, endCursor: null }, nodes: open } } } };
    }
    if (method === "DELETE" && failDelete.some((n) => path.includes(`/issues/${n}/labels/`))) {
      throw new Error("HTTP 502");
    }
    const page = /[?&]page=([0-9]+)/.exec(path);
    if (page && page[1] !== "1") {
      return [];
    }
    if (method === "GET" && path.startsWith(`/repos/${REPO}/issues?state=open&labels=${LABEL}`)) {
      return labeled.map((n) => ({ number: Number(n), pull_request: {}, labels: [{ name: LABEL }] }));
    }
    const match = /^\/repos\/[^/]+\/[^/]+\/(pulls|issues)\/([0-9]+)(\/[a-z]+)?/.exec(path);
    const entry = pulls[match?.[2]];
    if (method === "GET" && match[1] === "pulls" && !match[3]) return entry.pull;
    if (method === "GET" && match[1] === "pulls" && match[3] === "/files") {
      if (entry.files === null) throw new Error("HTTP 502");
      return entry.files ?? [SKILL_FILE];
    }
    if (method === "GET" && match[3] === "/comments") return entry.comments;
    if (method === "GET" && match[3] === "/events") return timeline;
    if (method === "GET" && match[3] === "/reviews") return [];
    if (method === "POST" || method === "DELETE") return null;
    throw new Error(`unexpected ${method} ${path}`);
  };
  return { github, calls };
}

const isWrite = (call) => call.method !== "GET" && call.path !== "/graphql";

test("main comments with the record's URL and head, then removes the label, and logs the outcome", async () => {
  const record = recordComment();
  const { github, calls } = fakeGitHub({
    7: { pull: pull(), comments: [holdComment(), record] },
    8: { pull: pull(), comments: [comment(holdLine("superseded"), { at: "2026-11-06T10:01:00Z" }), recordComment()] },
  });
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(line);
  const output = outputFile();
  try {
    const code = await main({
      env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output },
      github,
      now: () => Date.parse("2026-11-06T11:30:00Z"),
    });
    assert.equal(code, 0);
  } finally {
    console.log = log;
  }
  assert.equal(readFileSync(output, "utf8"), "released=7\n");
  const writes = calls.filter(isWrite);
  assert.deepEqual(
    writes.map((call) => `${call.method} ${call.path}`),
    [`POST /repos/${REPO}/issues/7/comments`, `DELETE /repos/${REPO}/issues/7/labels/${LABEL}`],
  );
  assert.ok(writes[0].body.body.includes(record.html_url));
  assert.ok(writes[0].body.body.includes(HEAD));
  assert.ok(lines.includes(`release-eval-hold: #7 released head=${HEAD} record=${record.html_url} wait-minutes=30`));
  assert.ok(lines.includes("release-eval-hold: #8 kept: no-eval-hold"));
  assert.deepEqual(
    calls.filter((call) => /\/(?:issues|pulls)\/8\b/.test(call.path)).map((call) => call.path.replace(/\?.*/, "")),
    [`/repos/${REPO}/issues/8/comments`],
  );
  assert.ok(lines.includes("release-eval-hold: held=2 released=1 kept=1 failed=0"));
});

test("mayRelease lets the lanes App's eval hold line through, and no one else's", () => {
  const app = comment(holdLine("eval"), { user: APP, app: { id: 1, slug: "lanes" } });
  assert.equal(mayRelease([app, recordComment()], HUMANS), null);
  assert.equal(mayRelease([app], HUMANS), "no-record");
  assert.equal(mayRelease([comment(holdLine("eval"), { user: STRANGER }), recordComment()], HUMANS), "no-eval-hold");
});

test("main releases a hold whose eval reason line is the lanes App's", async () => {
  const app = comment(holdLine("eval"), { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [app, recordComment()] } }, { timeline: appEvents });
  const log = console.log;
  console.log = () => {};
  try {
    assert.equal(await main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: outputFile() }, github, now: () => Date.parse("2026-11-06T11:30:00Z") }), 0);
  } finally {
    console.log = log;
  }
  assert.ok(calls.some((call) => call.method === "DELETE" && call.path === `/repos/${REPO}/issues/7/labels/${LABEL}`));
});

const WORKFLOW = { login: "github-actions[bot]", id: 41898282, type: "Bot" };
const RUN_ID = "44900000001";
const compareRun = (overrides = {}) => ({
  id: Number(RUN_ID),
  path: ".github/workflows/pr-run-plugin-evals.yml",
  event: "workflow_dispatch",
  head_branch: "main",
  status: "completed",
  conclusion: "success",
  run_attempt: 1,
  head_sha: "e".repeat(40),
  display_title: `eval-compare pr=7 head=${HEAD}`,
  repository: { full_name: REPO },
  head_repository: { full_name: REPO },
  ...overrides,
});
const ciRecord = (head = HEAD, { id = RUN_ID, user = WORKFLOW } = {}) =>
  comment(`Compare eval: PASS.\n\n${recordLine(head)}\n<!-- eval-pair-run id=${id} -->\n`, { user, app: { id: 15368, slug: "github-actions" } });

const vouched = (run) => {
  const vouch = runVouches(run, REPO, "main");
  return vouch === null ? new Map() : new Map([[RUN_ID, vouch]]);
};

test("a compare run's record releases the hold once the run reads back as this pull request's at this head", () => {
  const result = run({ comments: [holdComment(), ciRecord()], vouched: vouched(compareRun()) });
  assert.equal(result.release, true);
  assert.equal(result.head, HEAD);
});

test("a compare run's record whose run does not vouch for it releases nothing", () => {
  const cases = {
    "forged run id (the run never read)": new Map(),
    "wrong workflow path": vouched(compareRun({ path: ".github/workflows/pr-review-hosted.yml" })),
    "a branch other than the default": vouched(compareRun({ head_branch: "feature" })),
    "not a dispatch": vouched(compareRun({ event: "workflow_run" })),
    "a failed run": vouched(compareRun({ conclusion: "failure" })),
    "a run still going": vouched(compareRun({ status: "in_progress", conclusion: null })),
    "a re-run attempt": vouched(compareRun({ run_attempt: 2 })),
    "another repository's run": vouched(compareRun({ repository: { full_name: "someone/fork" } })),
    "a run for another head": vouched(compareRun({ display_title: `eval-compare pr=7 head=${OLD}` })),
    "a valid run of another pull request": vouched(compareRun({ display_title: `eval-compare pr=8 head=${HEAD}` })),
    "a run name in another shape": vouched(compareRun({ display_title: "PR Run Plugin Evals" })),
  };
  for (const [name, map] of Object.entries(cases)) {
    assert.equal(run({ comments: [holdComment(), ciRecord()], vouched: map }).reason, "no-record", name);
  }
});

test("a run that vouches counts only for a github-actions[bot] comment whose record head is the run's", () => {
  const good = vouched(compareRun());
  assert.equal(run({ comments: [holdComment(), ciRecord(HEAD, { user: STRANGER })], vouched: good }).reason, "no-record");
  assert.equal(run({ comments: [holdComment(), ciRecord(HEAD, { user: APP })], vouched: good }).reason, "no-record");
  assert.equal(run({ comments: [holdComment(), ciRecord(OLD)], vouched: good }).reason, "no-record");
  const twoRuns = comment(`${recordLine(HEAD)}\n<!-- eval-pair-run id=${RUN_ID} -->\n<!-- eval-pair-run id=1 -->`, { user: WORKFLOW });
  assert.equal(citedRun(twoRuns), null);
  assert.equal(citedRun(comment(`<!-- eval-pair-run id=${RUN_ID} -->`, { user: WORKFLOW })), null);
});

test("a listed human's record still releases with no run read", () => {
  assert.equal(run({ vouched: new Map() }).release, true);
});

test("mayRelease lets a cited run through to be read, and nothing without a record", () => {
  assert.equal(mayRelease([holdComment(), ciRecord()], HUMANS), null);
  assert.equal(mayRelease([holdComment(), ciRecord(HEAD, { user: STRANGER })], HUMANS), "no-record");
});

const quietMain = async (github) => {
  const log = console.log;
  const lines = [];
  console.log = (line) => lines.push(line);
  try {
    const code = await main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: outputFile() }, github, now: () => Date.parse("2026-11-06T11:30:00Z") });
    return { code, lines };
  } finally {
    console.log = log;
  }
};

test("main reads the cited run and releases on a compare run of this pull request at its head", async () => {
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), ciRecord()] } }, { runs: { [RUN_ID]: compareRun() } });
  const { code } = await quietMain(github);
  assert.equal(code, 0);
  assert.ok(calls.some((call) => call.method === "GET" && call.path === `/repos/${REPO}/actions/runs/${RUN_ID}`));
  assert.ok(calls.some((call) => call.method === "GET" && call.path.startsWith(`/repos/${REPO}/actions/runs/${RUN_ID}/jobs?`)), "reads the run's jobs");
  assert.ok(calls.some((call) => call.path === `/repos/${REPO}/compare/${"e".repeat(40)}...${TIP}`), "compares against the branch tip's SHA");
  const writes = calls.filter(isWrite);
  assert.deepEqual(writes.map((call) => call.method), ["POST", "DELETE"]);
  assert.ok(writes[0].body.body.includes(`compare run ${RUN_ID}`));
});

test("main keeps the hold when the cited run's commit is not on the default branch, as a tag named main's is", async () => {
  for (const compareStatus of ["diverged", "behind"]) {
    const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), ciRecord()] } }, { runs: { [RUN_ID]: compareRun() }, compareStatus });
    const { lines } = await quietMain(github);
    assert.deepEqual(calls.filter(isWrite), [], compareStatus);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"), compareStatus);
  }
  const { github: noTip, calls: noTipCalls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), ciRecord()] } }, { runs: { [RUN_ID]: compareRun() }, tip: null });
  const { lines: noTipLines } = await quietMain(noTip);
  assert.deepEqual(noTipCalls.filter(isWrite), [], "a tip that does not read keeps the hold");
  assert.ok(noTipLines.includes("release-eval-hold: #7 kept: no-record"));
  assert.ok(!noTipCalls.some((call) => /\/compare\/[^/]*\.\.\.main$/.test(call.path)), "never compares against the bare name a tag can answer");
  assert.equal(onDefaultBranch({ status: "identical" }), true);
  assert.equal(onDefaultBranch({ status: "ahead" }), true);
  assert.equal(onDefaultBranch(undefined), false);
  assert.equal(runVouches(compareRun({ head_sha: "main" }), REPO, "main"), null, "a run whose commit is not a SHA");
});

test("main keeps the hold when the cited run did not run Compare Record to success, as a run whose jobs all skipped did not", async () => {
  const skipped = (name) => ({ name, status: "completed", conclusion: "skipped" });
  const cases = {
    "every job skipped": { total_count: 3, jobs: [skipped("Compare Prepare"), skipped("Compare Verdict"), skipped("Compare Record")] },
    "no Compare Record job": { total_count: 1, jobs: [{ name: "Compare Prepare", status: "completed", conclusion: "success" }] },
    "Compare Record failed": { total_count: 1, jobs: [{ name: "Compare Record", status: "completed", conclusion: "failure" }] },
    "a jobs list past one page": { total_count: 101, jobs: RAN.jobs },
    "an unreadable answer": {},
  };
  for (const [name, answer] of Object.entries(cases)) {
    const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), ciRecord()] } }, { runs: { [RUN_ID]: compareRun() }, jobs: { [RUN_ID]: answer } });
    const { code, lines } = await quietMain(github);
    assert.equal(code, 0, name);
    assert.deepEqual(calls.filter(isWrite), [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"), name);
  }
});

test("main keeps the hold when the cited run is another pull request's or does not exist", async () => {
  for (const runs of [{ [RUN_ID]: compareRun({ display_title: `eval-compare pr=8 head=${HEAD}` }) }, {}]) {
    const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), ciRecord()] } }, { runs });
    const { code, lines } = await quietMain(github);
    assert.equal(code, 0);
    assert.deepEqual(calls.filter(isWrite), []);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"));
  }
});

test("main stops on the kill switch before any read, and names nothing to wake", async () => {
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), recordComment()] } });
  const output = outputFile();
  assert.equal(await main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output }, github }), 0);
  assert.equal(calls.length, 0);
  assert.equal(readFileSync(output, "utf8"), "");
});

test("a pull request whose label removal failed is not named to wake", async () => {
  const qualifies = () => ({ pull: pull(), comments: [holdComment(), recordComment()] });
  const { github } = fakeGitHub({ 7: qualifies(), 8: qualifies() }, { failDelete: [8] });
  const output = outputFile();
  const log = console.log;
  console.log = () => {};
  try {
    assert.equal(await main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: output }, github }), 1);
  } finally {
    console.log = log;
  }
  assert.equal(readFileSync(output, "utf8"), "released=7\n");
});

test("main releases at most RELEASES_PER_RUN a run", async () => {
  const pulls = Object.fromEntries(Array.from({ length: RELEASES_PER_RUN + 1 }, (_, i) => [String(10 + i), { pull: pull(), comments: [holdComment(), recordComment()] }]));
  const { github, calls } = fakeGitHub(pulls);
  const log = console.log;
  console.log = () => {};
  try {
    await main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED }, github });
  } finally {
    console.log = log;
  }
  assert.equal(calls.filter((call) => call.method === "DELETE").length, RELEASES_PER_RUN);
  const list = calls.find((call) => call.path.startsWith(`/repos/${REPO}/issues?state=open&labels=${LABEL}`));
  assert.match(list.path, /[?&]sort=created&direction=asc(&|$)/, "the oldest held pull request is read first, so the cap never strands it");
});

test("the eval-gated label is report-outcome's", () => {
  assert.equal(EVAL_GATED_LABEL, REPORT_OUTCOME_EVAL_GATED_LABEL);
});

const openNode = (number, { issueLabels = [EVAL_GATED_LABEL], labels = [], repo = REPO } = {}) => ({
  number,
  labels: { nodes: labels.map((name) => ({ name })) },
  closingIssuesReferences: { nodes: [{ number: 1, repository: { nameWithOwner: repo }, labels: { nodes: issueLabels.map((name) => ({ name })) } }] },
});

test("evalGatedIssue names an eval-gated issue in this repository the pull request closes, and no other", () => {
  assert.equal(evalGatedIssue(openNode(9), REPO), 1);
  assert.equal(evalGatedIssue(openNode(9, { issueLabels: ["bug"] }), REPO), null);
  assert.equal(evalGatedIssue(openNode(9, { repo: "someone/else" }), REPO), null);
  assert.equal(evalGatedIssue({ number: 9 }, REPO), null);
});

const appHold = () => comment(`Held for the eval.\n\n${holdLine("eval")}`, { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
const decideHold = (overrides = {}) => holdDecision({ pull: pull({ labels: [], user: PERSON }), comments: [], humans: HUMANS, ...overrides });

test("holdDecision holds a session-opened pull request with no eval record for its head", () => {
  assert.deepEqual(decideHold(), { hold: true });
  assert.deepEqual(decideHold({ comments: [recordComment(OLD)] }), { hold: true });
  assert.deepEqual(decideHold({ comments: [recordComment(HEAD, { user: STRANGER })] }), { hold: true });
  assert.deepEqual(decideHold({ comments: [comment(holdLine("eval"), { user: STRANGER })] }), { hold: true });
});

test("holdDecision leaves a pull request already held, held for eval before, recorded at its head, or no longer open", () => {
  assert.equal(decideHold({ pull: pull({ user: PERSON }) }).reason, "labeled");
  assert.equal(decideHold({ comments: [appHold()] }).reason, "held-before");
  assert.equal(decideHold({ comments: [recordComment()] }).reason, "record-at-head");
  assert.equal(decideHold({ pull: { ...pull({ labels: [] }), state: "closed" } }).reason, "not-open");
  assert.equal(decideHold({ pull: { ...pull({ labels: [] }), merged_at: "2026-11-06T12:00:00Z" } }).reason, "not-open");
});

const quiet = async (fn) => {
  const lines = [];
  const log = console.log;
  console.log = (line) => lines.push(line);
  try {
    return { code: await fn(), lines };
  } finally {
    console.log = log;
  }
};

test("main holds a session-opened pull request that closes an eval-gated issue: the label, then the eval reason comment", async () => {
  const { github, calls } = fakeGitHub({ 9: { pull: pull({ labels: [], user: PERSON }), comments: [] } }, { open: [openNode(9)], labeled: [] });
  const { code, lines } = await quiet(() => main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED }, github }));
  assert.equal(code, 0);
  const writes = calls.filter(isWrite);
  assert.deepEqual(
    writes.map((call) => `${call.method} ${call.path}`),
    [`POST /repos/${REPO}/issues/9/labels`, `POST /repos/${REPO}/issues/9/comments`],
  );
  assert.deepEqual(writes[0].body, { labels: [LABEL] });
  assert.deepEqual(markers(writes[1].body.body, /^<!-- pr-hold reason=([a-z0-9-]+) -->$/), ["eval"]);
  assert.match(writes[1].body.body, /#1\b/);
  assert.ok(lines.includes("release-eval-hold: #9 held for eval: it closes eval-gated #1"));
  assert.ok(lines.includes("release-eval-hold: eval-gated=1 holds-added=1 not-held=0 failed=0"));
  const posted = comment(writes[1].body.body, { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
  assert.equal(run({ comments: [posted, recordComment()], events: appEvents }).release, true);
  assert.equal(run({ comments: [posted], events: appEvents }).reason, "no-record");
});

test("main leaves a lane-opened pull request as report-outcome held it, and reads nothing for one whose issue is not eval-gated", async () => {
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull({ labels: [] }), comments: [appHold()] } },
    { open: [openNode(7), openNode(8, { labels: [LABEL] }), openNode(10, { issueLabels: ["bug"] })], labeled: [] },
  );
  const { code, lines } = await quiet(() => main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED }, github }));
  assert.equal(code, 0);
  assert.deepEqual(calls.filter(isWrite), []);
  assert.ok(lines.includes("release-eval-hold: #7 not held: held-before"));
  assert.ok(!calls.some((call) => /\/(?:issues|pulls)\/(?:8|10)\b/.test(call.path)));
});

test("a failed read of the open pull requests fails the run and still runs the release", async () => {
  const { github: inner, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), recordComment()] } });
  const github = async (method, path, body) => {
    if (path === "/graphql") {
      throw new Error("HTTP 502");
    }
    return inner(method, path, body);
  };
  const { code } = await quiet(() => main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED }, github }));
  assert.equal(code, 1);
  assert.ok(calls.some((call) => call.method === "DELETE" && call.path === `/repos/${REPO}/issues/7/labels/${LABEL}`));
});

const CANNOT_RUN_ID = "44900000002";
const CAPTURED_JOBS = JSON.parse(readFileSync(new URL("./fixtures/release-eval-hold-compare-jobs.json", import.meta.url), "utf8"));
const withJob = (answer, job) => ({ ...answer, total_count: answer.total_count + 1, jobs: [...answer.jobs, job] });
const cannotStartJob = (cause, overrides = {}) => {
  const prepare = CAPTURED_JOBS.jobs.find((job) => job.name === "Compare Prepare");
  return { ...prepare, id: prepare.id + 1, name: `${CANNOT_START_JOB}: ${cause}`, conclusion: "success", ...overrides };
};
const cannotStartJobs = (cause = "compare-refused", overrides = {}) =>
  withJob(
    { ...CAPTURED_JOBS, jobs: CAPTURED_JOBS.jobs.map((job) => (job.name === "Compare Prepare" ? { ...job, conclusion: "success" } : job)) },
    cannotStartJob(cause, overrides),
  );
const recordedToo = (answer) => ({ ...answer, jobs: answer.jobs.map((job) => (job.name === "Compare Record" ? { ...job, conclusion: "success" } : job)) });
const listedRun = (overrides = {}) =>
  compareRun({
    id: Number(CANNOT_RUN_ID),
    html_url: `https://github.com/${REPO}/actions/runs/${CANNOT_RUN_ID}`,
    created_at: "2026-11-06T10:30:00Z",
    display_title: `eval-compare pr=7 head=${HEAD} target=plugins/alpha`,
    ...overrides,
  });
const cannotStart = (head = HEAD, cause = "compare-refused") => ({
  head,
  cause,
  runs: [{ plugin: "alpha", cause, id: CANNOT_RUN_ID, html_url: `https://github.com/${REPO}/actions/runs/${CANNOT_RUN_ID}` }],
});

test("cannotStartCause reads the one Compare Cannot Start job's cause, and only a listed cause that succeeded", () => {
  for (const cause of CANNOT_START_CAUSES) {
    assert.equal(cannotStartCause(cannotStartJobs(cause)), cause);
  }
  const cases = {
    "a cause not on the list": cannotStartJobs("credit-stop"),
    "a cause that keeps the hold: only the selected cases need an ungranted tool": cannotStartJobs("compare-selection-not-granted"),
    "an evals-disabled job, a cause no run records any more": cannotStartJobs("evals-disabled"),
    "a job that failed": cannotStartJobs("compare-refused", { conclusion: "failure" }),
    "a job that skipped": cannotStartJobs("compare-refused", { conclusion: "skipped" }),
    "a job still going": cannotStartJobs("compare-refused", { status: "in_progress", conclusion: null }),
    "a name with text after the cause": cannotStartJobs("compare-refused x"),
    "two such jobs": withJob(cannotStartJobs(), cannotStartJob("compare-refused")),
    "a run whose record job succeeded too": recordedToo(cannotStartJobs()),
    "no such job, as in the captured run": CAPTURED_JOBS,
    "no such job in a run that recorded": RAN,
    "a jobs list past one page": { ...cannotStartJobs(), total_count: 101 },
    "an unreadable answer": {},
  };
  for (const [name, answer] of Object.entries(cases)) {
    assert.equal(cannotStartCause(answer), null, name);
  }
});

test("a compare run that recorded it cannot start at the current head releases an eval hold with no record", () => {
  for (const cause of CANNOT_START_CAUSES) {
    const result = run({ comments: [holdComment()], cannotStart: cannotStart(HEAD, cause) });
    assert.equal(result.release, true, cause);
    assert.equal(result.head, HEAD);
    assert.equal(result.cannotStart.cause, cause);
    assert.equal(result.record, undefined);
  }
});

test("a lane PR held for a person as well as for the eval keeps its label after a VALID record or a cannot-start record; an eval-only one releases", () => {
  const laneHold = (personHold) => comment(laneHoldComment(77, personHold), { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
  for (const [name, evidence] of [
    ["a VALID record", { comments: [laneHold(true), recordComment()] }],
    ["a cannot-start record", { comments: [laneHold(true)], cannotStart: cannotStart() }],
  ]) {
    assert.deepEqual(run({ ...evidence, events: appEvents }), { release: false, reason: "hold-reason-person" }, name);
  }
  assert.equal(run({ comments: [laneHold(false), recordComment()], events: appEvents }).release, true, "an eval-only lane hold releases on a VALID record");
  assert.equal(run({ comments: [laneHold(false)], cannotStart: cannotStart(), events: appEvents }).release, true, "an eval-only lane hold releases on a cannot-start record");
});

test("only a label the eval hold set is released: same actor as an eval reason line that followed it within the window", () => {
  const laneHold = (at) => comment(laneHoldComment(77, false), { user: APP, at, app: { id: 1, slug: "lanes" } });
  const evidence = [
    ["a VALID record", { comments: [laneHold("2026-11-06T10:01:00Z"), recordComment()] }],
    ["a cannot-start record", { comments: [laneHold("2026-11-06T10:01:00Z")], cannotStart: cannotStart() }],
  ];
  for (const [name, overrides] of evidence) {
    assert.equal(run({ ...overrides, events: appEvents }).release, true, `the lanes App's label and eval comment in one report-outcome run release on ${name}`);
    assert.deepEqual(run({ ...overrides, events }), { release: false, reason: "label-not-eval-owned" }, `a person's label with a later lanes eval comment stays on ${name}`);
  }
  const late = laneHold(new Date(Date.parse(LABELED_AT) + OWN_LABEL_WINDOW_MS + 1000).toISOString());
  assert.equal(run({ comments: [late, recordComment()], events: appEvents }).reason, "label-not-eval-owned", "an eval comment past the window does not own the label");
  const edge = laneHold(new Date(Date.parse(LABELED_AT) + OWN_LABEL_WINDOW_MS).toISOString());
  assert.equal(run({ comments: [edge, recordComment()], events: appEvents }).release, true, "an eval comment at the window's end owns the label");
  const other = { login: "member", id: 7, type: "User" };
  const otherHold = comment(holdLine("eval"), { user: other, at: "2026-11-06T10:01:00Z" });
  assert.equal(run({ comments: [otherHold, recordComment()], humans: new Set([PERSON.id, other.id]) }).reason, "label-not-eval-owned", "another listed human's eval comment does not own the label");
  const unread = [{ ...labeledBy(PERSON), actor: undefined }];
  assert.equal(run({ events: unread }).reason, "label-not-eval-owned", "a label event with no actor is not the eval hold's");
});

test("a label re-added by a different actor after an eval release stays, even with a new record and a new lanes eval comment", () => {
  const laneHold = comment(laneHoldComment(77, false), { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
  const timeline = [...appEvents, { event: "unlabeled", label: { name: LABEL }, created_at: "2026-11-06T11:00:00Z" }, labeledBy(PERSON, "2026-11-06T12:00:00Z")];
  const record = recordComment(HEAD, { at: "2026-11-06T12:30:00Z" });
  assert.equal(run({ comments: [laneHold, recordComment()], events: appEvents }).release, true, "the first, App-set label releases");
  assert.equal(run({ comments: [laneHold, recordComment(), record], events: timeline }).reason, "no-hold-reason");
  const laneAgain = comment(laneHoldComment(77, false), { user: APP, at: "2026-11-06T12:02:00Z", app: { id: 1, slug: "lanes" } });
  assert.equal(run({ comments: [laneHold, laneAgain, record], events: timeline }).reason, "label-not-eval-owned");
  assert.equal(run({ comments: [laneHold, laneAgain], events: timeline, cannotStart: cannotStart() }).reason, "label-not-eval-owned");
});

test("report-outcome's person hold on a PR that is not eval-gated outlasts a later eval-only reason line by the same App", () => {
  const person = comment(personHoldComment(77), { user: APP, at: "2026-11-06T10:00:30Z", app: { id: 1, slug: "lanes" } });
  const laneEval = comment(laneHoldComment(77, false), { user: APP, at: "2026-11-06T10:01:00Z", app: { id: 1, slug: "lanes" } });
  assert.deepEqual(run({ comments: [person, laneEval, recordComment()], events: appEvents }), { release: false, reason: "hold-reason-person" });
  assert.deepEqual(run({ comments: [person, laneEval], events: appEvents, cannotStart: cannotStart() }), { release: false, reason: "hold-reason-person" });
});

test("a missing record alone, or a cannot-start record for another head or with an unknown cause, keeps the hold", () => {
  assert.equal(run({ comments: [holdComment()] }).reason, "no-record");
  assert.equal(run({ comments: [holdComment()], cannotStart: cannotStart(OLD) }).reason, "no-record");
  assert.equal(run({ comments: [holdComment(), recordComment(OLD)], cannotStart: cannotStart(OLD) }).reason, "record-head-mismatch");
  assert.equal(run({ comments: [holdComment()], cannotStart: { ...cannotStart(), cause: "credit-stop" } }).reason, "no-record");
  assert.equal(run({ comments: [holdComment()], cannotStart: { ...cannotStart(), cause: "evals-disabled" } }).reason, "no-record");
});

test("a cannot-start record lifts only an eval hold: another reason still keeps it, body text and comments do not", () => {
  const superseded = comment(holdLine("superseded"), { at: "2026-11-06T10:02:00Z" });
  assert.equal(run({ comments: [holdComment(), superseded], cannotStart: cannotStart() }).reason, "hold-reason-superseded");
  const split = comment(holdLine("eval-split"), { at: "2026-11-06T10:02:00Z" });
  assert.equal(run({ comments: [holdComment(), split], cannotStart: cannotStart() }).reason, "split-no-runs");
  assert.equal(run({ pull: pull({ body: "Closes #1\n\nHold: waiting on the desk" }), comments: [holdComment()], cannotStart: cannotStart() }).release, true);
  const veto = comment("Do not merge yet.", { at: "2026-11-06T10:05:00Z" });
  assert.equal(run({ comments: [holdComment(), veto], cannotStart: cannotStart() }).release, true);
});

test("a VALID no-loss record at the head still wins over a cannot-start record", () => {
  const record = recordComment();
  const result = run({ comments: [holdComment(), record], cannotStart: cannotStart() });
  assert.equal(result.record, record);
  assert.equal(result.cannotStart, undefined);
});

test("main lists the compare runs, reads the newest one naming the pull request and its head, and releases on its cannot-start cause", async () => {
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment()] } },
    { listed: [listedRun(), listedRun({ id: 1, display_title: `eval-compare pr=8 head=${HEAD}` })], jobs: { [CANNOT_RUN_ID]: cannotStartJobs("compare-refused") } },
  );
  const { code, lines } = await quietMain(github);
  assert.equal(code, 0);
  assert.ok(calls.some((call) => call.path === `/repos/${REPO}/actions/runs/${CANNOT_RUN_ID}/jobs?filter=all&per_page=100`), "reads the run's jobs");
  assert.ok(calls.some((call) => call.path === `/repos/${REPO}/compare/${"e".repeat(40)}...${TIP}`), "compares the run's commit against the branch tip");
  const writes = calls.filter(isWrite);
  assert.deepEqual(
    writes.map((call) => `${call.method} ${call.path}`),
    [`POST /repos/${REPO}/issues/7/comments`, `DELETE /repos/${REPO}/issues/7/labels/${LABEL}`],
  );
  const body = writes[0].body.body;
  assert.deepEqual([...ownLines(body)][0], cannotStartMarker(HEAD, cannotStart(HEAD, "compare-refused")));
  assert.match(body, /merges first/);
  assert.match(body, /a FAIL reverts it/);
  assert.ok(body.includes(`https://github.com/${REPO}/actions/runs/${CANNOT_RUN_ID}`));
  assert.ok(lines.includes(`release-eval-hold: #7 released head=${HEAD} cannot-start=compare-refused run=https://github.com/${REPO}/actions/runs/${CANNOT_RUN_ID}`));
});

test("main releases on a compare run that recorded a stopped evals key, and its comment carries the marker the merging session lists", async () => {
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()] } }, { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs("compare-key-stopped") } });
  const { code } = await quietMain(github);
  assert.equal(code, 0);
  const writes = calls.filter(isWrite);
  assert.deepEqual(
    writes.map((call) => `${call.method} ${call.path}`),
    [`POST /repos/${REPO}/issues/7/comments`, `DELETE /repos/${REPO}/issues/7/labels/${LABEL}`],
  );
  const marker = [...ownLines(writes[0].body.body)][0];
  assert.equal(marker, `<!-- eval-hold-released head=${HEAD} cannot-start=compare-key-stopped run=${CANNOT_RUN_ID} -->`);
  assert.ok(marker.includes("cannot-start=compare-"), "docs/review/evals.md lists the merged PRs that owe their run by this text");
});

test("main does not comment twice for a cannot-start release it already explained", async () => {
  const explained = comment(cannotStartMarker(HEAD, cannotStart()), { user: APP, at: "2026-11-06T10:40:00Z", app: { id: 1, slug: "lanes" } });
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), explained] } }, { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() } });
  await quietMain(github);
  assert.deepEqual(calls.filter(isWrite).map((call) => call.method), ["DELETE"]);
});

test("main keeps the hold when no compare run names the pull request, reading nothing past its comments and the one run list", async () => {
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment()] }, 8: { pull: pull(), comments: [holdComment()] } },
    { listed: [listedRun({ display_title: `eval-compare pr=9 head=${HEAD}` }), listedRun({ display_title: "PR Run Plugin Evals" })] },
  );
  const { lines } = await quietMain(github);
  assert.deepEqual(calls.filter(isWrite), []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"));
  assert.ok(lines.includes("release-eval-hold: #8 kept: no-record"));
  assert.equal(calls.filter((call) => call.path.includes(COMPARE_RUNS_LIST)).length, 1, "one list serves every held pull request");
  assert.ok(!calls.some((call) => /\/pulls\/[78]$|\/jobs\?/.test(call.path)));
});

test("main keeps the hold when the newest compare run at the head started, or the cannot-start run does not vouch", async () => {
  const started = listedRun({ id: 2, created_at: "2026-11-06T10:45:00Z", conclusion: "failure" });
  const going = listedRun({ id: 3, created_at: "2026-11-06T10:45:00Z", status: "in_progress", conclusion: null });
  const cases = {
    "a newer run that failed": { listed: [started, listedRun()] },
    "a newer run still going": { listed: [going, listedRun()] },
    "a newer run that recorded": { listed: [listedRun({ id: 2, created_at: "2026-11-06T10:45:00Z" }), listedRun()], jobs: { 2: RAN, [CANNOT_RUN_ID]: cannotStartJobs() } },
    "a run for another head": { listed: [listedRun({ display_title: `eval-compare pr=7 head=${OLD}` })] },
    "a re-run attempt": { listed: [listedRun({ run_attempt: 2 })] },
    "a branch other than the default": { listed: [listedRun({ head_branch: "feature" })] },
    "another repository's run": { listed: [listedRun({ head_repository: { full_name: "someone/fork" } })] },
    "a run that recorded no cause": { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: RAN } },
    "a cause off the list": { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs("credit-stop") } },
    "an evals-disabled job": { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs("evals-disabled") } },
    "a commit off the default branch": { listed: [listedRun()], compareStatus: "diverged" },
    "a tip that does not read": { listed: [listedRun()], tip: null },
    "a run list that does not read": { listed: null },
  };
  for (const [name, options] of Object.entries(cases)) {
    const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()] } }, { jobs: { [CANNOT_RUN_ID]: cannotStartJobs() }, ...options });
    const { code, lines } = await quietMain(github);
    assert.equal(code, 0, name);
    assert.deepEqual(calls.filter(isWrite), [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"), name);
  }
});

const RELABELED_AT = "2026-11-06T12:00:00Z";
const relabeled = [
  ...events,
  { event: "unlabeled", label: { name: LABEL }, created_at: "2026-11-06T11:00:00Z" },
  labeledBy(PERSON, RELABELED_AT),
];
const reHold = () => comment(`Held again.\n${holdLine("eval")}`, { at: "2026-11-06T12:01:00Z" });

test("a hold put back after a cannot-start release waits for a compare run started since", async () => {
  const before = fakeGitHub({ 7: { pull: pull(), comments: [holdComment(), reHold()] } }, { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() }, timeline: relabeled });
  const { lines } = await quietMain(before.github);
  assert.deepEqual(before.calls.filter(isWrite), []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"));
  assert.ok(!before.calls.some((call) => call.path.includes("/jobs?")), "the run before the label is not read");
  const after = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment(), reHold()] } },
    { listed: [listedRun({ created_at: "2026-11-06T12:30:00Z" })], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() }, timeline: relabeled },
  );
  await quietMain(after.github);
  assert.deepEqual(after.calls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"]);
});

test("the newest compare run at the head decides even when a record comment vouches for it", async () => {
  const recorded = listedRun({ id: Number(RUN_ID), created_at: "2026-11-06T10:45:00Z" });
  const laterOld = recordComment(OLD, { at: "2026-11-06T11:30:00Z" });
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment(), ciRecord(), laterOld] } },
    { runs: { [RUN_ID]: compareRun() }, listed: [recorded, listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() } },
  );
  const { lines } = await quietMain(github);
  assert.deepEqual(calls.filter(isWrite), []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: record-head-mismatch"));
  assert.ok(!calls.some((call) => call.path.startsWith(`/repos/${REPO}/actions/runs/${CANNOT_RUN_ID}/jobs?`)), "the older cannot-start run is not read");
});

const otherRuns = (count, at) => Array.from({ length: count }, (_, i) => listedRun({ id: 900000 + i, created_at: at, display_title: `eval-compare pr=8 head=${HEAD}` }));

test("main pages the compare runs back to the hold's start", async () => {
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment()] } },
    { listed: [...otherRuns(100, "2026-11-06T10:50:00Z"), listedRun(), ...otherRuns(100, "2026-11-06T09:00:00Z")], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() } },
  );
  await quietMain(github);
  assert.deepEqual(calls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"]);
  assert.deepEqual(
    calls.filter((call) => call.path.includes(COMPARE_RUNS_LIST)).map((call) => call.path.slice(-7)),
    ["&page=1", "&page=2"],
    "stops at the first page that reaches back past the label",
  );
});

test("a compare run list cut off before the hold's start releases nothing", async () => {
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment()] } },
    { listed: [listedRun({ created_at: "2026-11-06T10:50:00Z" }), ...otherRuns(COMPARE_RUN_PAGES * 100, "2026-11-06T10:40:00Z")], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() } },
  );
  const { code, lines } = await quietMain(github);
  assert.equal(code, 0);
  assert.deepEqual(calls.filter(isWrite), []);
  assert.equal(calls.filter((call) => call.path.includes(COMPARE_RUNS_LIST)).length, COMPARE_RUN_PAGES);
  assert.ok(lines.includes(`release-eval-hold: #7 the compare runs since ${LABELED_AT} run past ${COMPARE_RUN_PAGES} pages; no cannot-start run counts`));
  assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"));
});

const LOSS_RUN_ID = 44900000003;
const lossJobs = () => ({
  ...CAPTURED_JOBS,
  jobs: CAPTURED_JOBS.jobs.map((job) =>
    job.name === "Compare Prepare" ? { ...job, conclusion: "success" } : job.name === VERDICT_JOB ? { ...job, conclusion: "failure" } : job,
  ),
});
const lossRun = (overrides = {}) => listedRun({ id: LOSS_RUN_ID, created_at: "2026-11-06T10:20:00Z", conclusion: "failure", ...overrides });

test("verdictFailed reads a failed Compare Verdict, and counts an unreadable or partial answer", () => {
  assert.equal(verdictFailed(lossJobs()), true);
  assert.equal(verdictFailed({ ...lossJobs(), total_count: 101 }), true);
  assert.equal(verdictFailed({}), true);
  assert.equal(verdictFailed(CAPTURED_JOBS), false, "a run whose arms never started measured nothing");
  assert.equal(verdictFailed(RAN), false);
});

test("an older run at the head that measured a loss keeps the hold a newer cannot-start run would lift", async () => {
  const cases = {
    "an older run whose Compare Verdict failed": { listed: [listedRun(), lossRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs(), [LOSS_RUN_ID]: lossJobs() } },
    "an older run still going": { listed: [listedRun(), lossRun({ status: "in_progress", conclusion: null })] },
    "an older run re-run": { listed: [listedRun(), lossRun({ conclusion: "success", run_attempt: 2 })] },
    "an older failed run whose jobs answer is unreadable": { listed: [listedRun(), lossRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs(), [LOSS_RUN_ID]: {} } },
  };
  for (const [name, options] of Object.entries(cases)) {
    const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()] } }, { jobs: { [CANNOT_RUN_ID]: cannotStartJobs() }, ...options });
    const { code, lines } = await quietMain(github);
    assert.equal(code, 0, name);
    assert.deepEqual(calls.filter(isWrite), [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"), name);
    assert.ok(lines.some((line) => line.startsWith(`release-eval-hold: run ${CANNOT_RUN_ID} cannot start, but run ${LOSS_RUN_ID} `)), name);
  }
});

test("an older run at the head whose arms never started, or one from before the hold, does not keep the hold", async () => {
  for (const [name, older] of Object.entries({
    "failed before its arms": lossRun(),
    "measured a loss before the label": lossRun({ created_at: "2026-11-06T09:00:00Z" }),
  })) {
    const jobs = { [CANNOT_RUN_ID]: cannotStartJobs(), [LOSS_RUN_ID]: name === "failed before its arms" ? CAPTURED_JOBS : lossJobs() };
    const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()] } }, { listed: [listedRun(), older], jobs });
    await quietMain(github);
    assert.deepEqual(calls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"], name);
  }
});

const BETA_RUN_ID = "44900000004";
const betaRun = (overrides = {}) =>
  listedRun({ id: Number(BETA_RUN_ID), html_url: `https://github.com/${REPO}/actions/runs/${BETA_RUN_ID}`, display_title: `eval-compare pr=7 head=${HEAD} target=plugins/beta`, ...overrides });

test("evalPlugins names each plugin whose skill, agent or context text changes, else each plugin changed at all, and nothing from a list cut short", () => {
  const files = [
    { filename: "plugins/beta/agents/a.md" },
    { filename: "plugins/alpha/skills/x/SKILL.md" },
    { filename: "plugins/gamma/evals/case/prompt.md" },
    { filename: "plugins/delta/reference/r.md" },
    { filename: "plugins/zeta/context/new.md", previous_filename: "plugins/eta/context/old.md" },
  ];
  assert.deepEqual(evalPlugins(files, files.length), ["alpha", "beta", "eta", "zeta"]);
  assert.deepEqual(evalPlugins([{ filename: "plugins/gamma/evals/case/prompt.md" }], 1), ["gamma"]);
  assert.deepEqual(evalPlugins([{ filename: "plugins/delta/reference/r.md" }, { filename: "plugins/gamma/.claude-plugin/plugin.json" }], 2), ["delta", "gamma"]);
  assert.deepEqual(evalPlugins([{ filename: "docs/review/evals.md" }], 1), []);
  assert.equal(evalPlugins(files, files.length + 1), null);
  assert.equal(evalPlugins(undefined, 1), null);
  assert.equal(evalPlugins(files, undefined), null);
});

test("a refusal for a plugin whose text the pull request does not change keeps the hold over another plugin's cut", async () => {
  const files = [SKILL_FILE, { filename: "plugins/beta/evals/case/prompt.md" }];
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull({ changedFiles: 2 }), comments: [holdComment()], files } },
    { listed: [betaRun()], jobs: { [BETA_RUN_ID]: cannotStartJobs() } },
  );
  const { code, lines } = await quietMain(github);
  assert.equal(code, 0);
  assert.deepEqual(calls.filter(isWrite), []);
  assert.ok(lines.includes(`release-eval-hold: no compare run at ${HEAD} since the hold names alpha as its target`));
  assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"));
});

test("a refused run for every plugin whose text the pull request changes releases the hold, and the comment names each", async () => {
  const files = [SKILL_FILE, { filename: "plugins/beta/agents/a.md" }];
  const { github, calls } = fakeGitHub(
    { 7: { pull: pull({ changedFiles: 2 }), comments: [holdComment()], files } },
    { listed: [betaRun({ created_at: "2026-11-06T10:40:00Z" }), listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs(), [BETA_RUN_ID]: cannotStartJobs() } },
  );
  await quietMain(github);
  const writes = calls.filter(isWrite);
  assert.deepEqual(writes.map((call) => call.method), ["POST", "DELETE"]);
  const body = writes[0].body.body;
  assert.equal([...ownLines(body)][0], `<!-- eval-hold-released head=${HEAD} cannot-start=compare-refused run=${CANNOT_RUN_ID},${BETA_RUN_ID} -->`);
  assert.ok(body.includes(`\`alpha\` https://github.com/${REPO}/actions/runs/${CANNOT_RUN_ID}`));
  assert.ok(body.includes(`\`beta\` https://github.com/${REPO}/actions/runs/${BETA_RUN_ID}`));
  assert.match(body, /affected cases run in a suite run on the default branch/);
});

test("one plugin refused and the other without a refused run keeps the hold", async () => {
  const files = [SKILL_FILE, { filename: "plugins/beta/agents/a.md" }];
  const cases = {
    "no run for beta": { listed: [listedRun()] },
    "beta's newest run recorded no cause": { listed: [betaRun(), listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs(), [BETA_RUN_ID]: RAN } },
  };
  for (const [name, options] of Object.entries(cases)) {
    const { github, calls } = fakeGitHub({ 7: { pull: pull({ changedFiles: 2 }), comments: [holdComment()], files } }, { jobs: { [CANNOT_RUN_ID]: cannotStartJobs() }, ...options });
    const { lines } = await quietMain(github);
    assert.deepEqual(calls.filter(isWrite), [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"), name);
  }
});

test("a pull request that changes no skill, agent or context text releases on a refused run for each plugin it changes", async () => {
  const files = [{ filename: "plugins/alpha/reference/r.md" }];
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()], files } }, { listed: [listedRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs() } });
  await quietMain(github);
  assert.deepEqual(calls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"]);
});

test("a files read that fails or is cut short, a pull request that changes no plugin, or a run name without a target keeps the hold", async () => {
  const cases = {
    "a files read that fails": [{ pull: pull(), comments: [holdComment()], files: null }, { listed: [listedRun()] }],
    "a files list cut short": [{ pull: pull({ changedFiles: 2 }), comments: [holdComment()] }, { listed: [listedRun()] }],
    "no plugin file": [{ pull: pull(), comments: [holdComment()], files: [{ filename: "docs/review/evals.md" }] }, { listed: [listedRun()] }],
    "a run name without a target": [{ pull: pull(), comments: [holdComment()] }, { listed: [listedRun({ display_title: `eval-compare pr=7 head=${HEAD}` })] }],
  };
  for (const [name, [entry, options]] of Object.entries(cases)) {
    const { github, calls } = fakeGitHub({ 7: entry }, { jobs: { [CANNOT_RUN_ID]: cannotStartJobs() }, ...options });
    const { code, lines } = await quietMain(github);
    assert.equal(code, 0, name);
    assert.deepEqual(calls.filter(isWrite), [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: no-record"), name);
  }
});

test("an older loss for another plugin at the head does not keep a refused plugin's release, and one for the same plugin does", async () => {
  const betaLoss = lossRun({ display_title: `eval-compare pr=7 head=${HEAD} target=plugins/beta` });
  const other = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()] } }, { listed: [listedRun(), betaLoss], jobs: { [CANNOT_RUN_ID]: cannotStartJobs(), [LOSS_RUN_ID]: lossJobs() } });
  await quietMain(other.github);
  assert.deepEqual(other.calls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"]);
  const same = fakeGitHub({ 7: { pull: pull(), comments: [holdComment()] } }, { listed: [listedRun(), lossRun()], jobs: { [CANNOT_RUN_ID]: cannotStartJobs(), [LOSS_RUN_ID]: lossJobs() } });
  await quietMain(same.github);
  assert.deepEqual(same.calls.filter(isWrite), []);
});

const splitHold = (user = PERSON) => comment(`Split across dispatches.\n${holdLine("eval-split")}`, { user, at: "2026-11-06T10:02:00Z" });
const passRun = (id, overrides = {}) =>
  listedRun({ id, html_url: `https://github.com/${REPO}/actions/runs/${id}`, display_title: `eval-compare pr=7 head=${HEAD} target=plugins/alpha`, ...overrides });
const gradedRecord = (id, names, head = HEAD) =>
  comment(`Compare eval: PASS.\n\n${recordLine(head)}\n<!-- eval-pair-run id=${id} -->\n<!-- eval-pair-cases names=${names} -->\n`, { user: WORKFLOW, app: { id: 15368, slug: "github-actions" } });
const AFFECTED = { "plugins/alpha": { cases: ["a", "b", "c"] } };
const SPLIT_RUNS = [passRun(5001, { created_at: "2026-11-06T10:40:00Z" }), passRun(5002)];
const RECORDS = [gradedRecord(5001, "a b"), gradedRecord(5002, "c")];

const splitMain = async ({ comments = [holdComment(), splitHold(), ...RECORDS], listed = SPLIT_RUNS, affected = AFFECTED, timeline = events, jobs = {}, env = {} } = {}) => {
  const { github, calls } = fakeGitHub({ 7: { pull: pull(), comments } }, { listed, jobs, timeline });
  const reads = [];
  const log = console.log;
  const lines = [];
  console.log = (line) => lines.push(line);
  try {
    const code = await main({
      env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED, GITHUB_OUTPUT: outputFile(), ...env },
      github,
      readAffected: (request) => {
        reads.push(request);
        return affected;
      },
    });
    return { code, lines, calls, reads, writes: calls.filter(isWrite) };
  } finally {
    console.log = log;
  }
};

test("gradedCases reads the cases a run's own record graded at the head, and none it cannot trust", () => {
  assert.deepEqual(gradedCases([gradedRecord(5001, "a  b-1 c.d")], "5001", HEAD), ["a", "b-1", "c.d"]);
  assert.deepEqual(gradedCases([gradedRecord(5001, "")], "5001", HEAD), []);
  assert.deepEqual(gradedCases([gradedRecord(5001, "a"), gradedRecord(5001, "a")], "5001", HEAD), ["a"], "a re-posted record agrees");
  const cases = {
    "a record without the graded line, as one posted before it existed": [ciRecord(HEAD, { id: "5001" })],
    "records of the run that disagree": [gradedRecord(5001, "a"), gradedRecord(5001, "a b")],
    "another run's record": [gradedRecord(5002, "a")],
    "a record for another head": [gradedRecord(5001, "a", OLD)],
    "a graded line from an account other than the workflow's": [comment(`${recordLine(HEAD)}\n<!-- eval-pair-run id=5001 -->\n<!-- eval-pair-cases names=a -->`, { user: STRANGER })],
    "a fenced graded line": [comment(`${recordLine(HEAD)}\n<!-- eval-pair-run id=5001 -->\n\`\`\`\n<!-- eval-pair-cases names=a -->\n\`\`\``, { user: WORKFLOW })],
  };
  for (const [name, comments] of Object.entries(cases)) {
    assert.equal(gradedCases(comments, "5001", HEAD), null, name);
  }
});

test("splitCoverage covers a plugin only when its passing runs together ran every affected case", () => {
  const runs = [{ plugin: "alpha", cases: ["a", "b"] }, { plugin: "alpha", cases: ["c"] }];
  assert.deepEqual(splitCoverage({ affected: AFFECTED, plugins: ["alpha"], passRuns: runs }), { covered: true, missing: [] });
  assert.deepEqual(splitCoverage({ affected: AFFECTED, plugins: ["alpha"], passRuns: runs.slice(0, 1) }), { covered: false, missing: ["alpha/c"] });
  assert.deepEqual(splitCoverage({ affected: AFFECTED, plugins: ["alpha"], passRuns: [{ plugin: "alpha", cases: null }] }), { covered: false, missing: ["alpha/a", "alpha/b", "alpha/c"] });
  assert.deepEqual(splitCoverage({ affected: {}, plugins: ["alpha", "beta"], passRuns: runs }), { covered: false, missing: ["beta"] }, "each plugin of the eval set needs a passing run");
  const wider = { ...AFFECTED, "plugins/gamma": { cases: ["g"] }, "plugins/delta": { cases: [] } };
  assert.deepEqual(splitCoverage({ affected: wider, plugins: ["alpha"], passRuns: runs }), { covered: false, missing: ["gamma"] }, "an affected case in another plugin needs its own run");
});

test("every passing run at the head covering the affected set releases a split hold, once, with a split marker", async () => {
  const { code, writes, reads, lines } = await splitMain();
  assert.equal(code, 0);
  assert.deepEqual(writes.map((call) => `${call.method} ${call.path}`), [`POST /repos/${REPO}/issues/7/comments`, `DELETE /repos/${REPO}/issues/7/labels/${LABEL}`]);
  const body = writes[0].body.body;
  assert.equal([...ownLines(body)][0], `<!-- eval-hold-released head=${HEAD} split=5001,5002 -->`);
  assert.ok(body.includes(`\`alpha\` https://github.com/${REPO}/actions/runs/5001`));
  assert.deepEqual(reads, [{ number: 7, base: undefined, head: HEAD }]);
  assert.ok(lines.includes(`release-eval-hold: #7 released head=${HEAD} split=https://github.com/${REPO}/actions/runs/5001,https://github.com/${REPO}/actions/runs/5002`));
  const explained = comment(splitMarker(HEAD, { runs: [{ id: "5001" }, { id: "5002" }] }), { user: APP, at: "2026-11-06T10:50:00Z", app: { id: 1, slug: "lanes" } });
  const again = await splitMain({ comments: [holdComment(), splitHold(), ...RECORDS, explained] });
  assert.deepEqual(again.writes.map((call) => call.method), ["DELETE"]);
});

test("a run a compare record already vouched for is not read back again", async () => {
  const { calls } = await splitMain();
  assert.equal(calls.filter((call) => call.path.includes("/actions/runs/5001/jobs?")).length, 1);
  const { github, calls: vouchedCalls } = fakeGitHub(
    { 7: { pull: pull(), comments: [holdComment(), splitHold(), ...RECORDS] } },
    { listed: SPLIT_RUNS, runs: { 5001: compareRun({ id: 5001, display_title: SPLIT_RUNS[0].display_title }) } },
  );
  await quiet(() => main({ env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", TRUSTED_ACTORS_PATH: TRUSTED }, github, readAffected: () => AFFECTED }));
  assert.equal(vouchedCalls.filter((call) => call.path.includes("/actions/runs/5001/jobs?")).length, 1, "read once, by the record's read-back");
  assert.deepEqual(vouchedCalls.filter(isWrite).map((call) => call.method), ["POST", "DELETE"]);
});

test("a missing affected case keeps the split hold and names the reason and the case", async () => {
  const { writes, lines } = await splitMain({ listed: SPLIT_RUNS.slice(0, 1) });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/c)"));
});

test("a case a passing run dropped stays missing; only the cases its record graded cover", async () => {
  const dropped = await splitMain({ comments: [holdComment(), splitHold(), gradedRecord(5001, "a"), gradedRecord(5002, "c")] });
  assert.deepEqual(dropped.writes, []);
  assert.ok(dropped.lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/b)"));
  const graded = await splitMain({ comments: [holdComment(), splitHold(), gradedRecord(5001, "a"), gradedRecord(5002, "b c")] });
  assert.deepEqual(graded.writes.map((call) => call.method), ["POST", "DELETE"], "the same cases graded across other runs cover");
  const unread = await splitMain({ comments: [holdComment(), splitHold(), ciRecord(HEAD, { id: "5001" }), gradedRecord(5002, "c")] });
  assert.deepEqual(unread.writes, []);
  assert.ok(unread.lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/a alpha/b)"), "a record that names no graded cases covers none");
});

test("a LOSS or VOID run, a pending run or a re-run at the head keeps the split hold", async () => {
  const failed = passRun(5003, { conclusion: "failure", created_at: "2026-11-06T10:45:00Z" });
  for (const [name, options] of Object.entries({
    "a run whose Compare Verdict failed, as a LOSS or VOID does": { listed: [...SPLIT_RUNS, failed], jobs: { 5003: lossJobs() } },
    "a run still going": { listed: [...SPLIT_RUNS, passRun(5003, { status: "in_progress", conclusion: null })] },
    "a re-run": { listed: [...SPLIT_RUNS.slice(0, 1), passRun(5002, { run_attempt: 2 })] },
  })) {
    const { writes, lines, reads } = await splitMain(options);
    assert.deepEqual(writes, [], name);
    assert.ok(lines.includes("release-eval-hold: #7 kept: split-run-unsettled"), name);
    assert.deepEqual(reads, [], `${name}: select-cases never runs`);
  }
});

test("a run from before the label's newest add neither blocks nor covers", async () => {
  const before = { created_at: "2026-11-06T09:00:00Z" };
  const oldLoss = passRun(5003, { ...before, conclusion: "failure" });
  const released = await splitMain({ listed: [...SPLIT_RUNS, oldLoss], jobs: { 5003: lossJobs() } });
  assert.deepEqual(released.writes.map((call) => call.method), ["POST", "DELETE"]);
  const { writes, lines } = await splitMain({ listed: [SPLIT_RUNS[0], passRun(5002, before)] });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-missing (alpha/c)"));
});

test("an unreadable select-cases result keeps the split hold", async () => {
  const { writes, lines } = await splitMain({ affected: null });
  assert.deepEqual(writes, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: split-coverage-unreadable"));
  assert.equal(readAffected({ number: 7, base: "main", head: HEAD }), null, "a base that is not a SHA reads nothing");
});

test("an unlisted label or split-line author keeps the split hold", async () => {
  const stranger = await splitMain({ timeline: [labeledBy(STRANGER)] });
  assert.deepEqual(stranger.writes, []);
  assert.ok(stranger.lines.includes("release-eval-hold: #7 kept: label-not-eval-owned"));
  const line = await splitMain({ comments: [holdComment(), splitHold(STRANGER), ...RECORDS] });
  assert.deepEqual(line.writes, []);
  assert.ok(line.lines.includes("release-eval-hold: #7 kept: hold-reason-unlisted-author"));
});

test("merge.eval-split-release false keeps a split hold as before", async () => {
  const { writes, lines, reads } = await splitMain({ env: { EVAL_SPLIT_RELEASE: "false" } });
  assert.deepEqual(writes, []);
  assert.deepEqual(reads, []);
  assert.ok(lines.includes("release-eval-hold: #7 kept: hold-reason-eval-split"));
});
