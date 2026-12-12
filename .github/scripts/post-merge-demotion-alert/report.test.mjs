import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { LOG_MARKER, MARKER_PATTERN, revertMarker } from "./red-main.mjs";
import { report, writeReportOutputs } from "./report.mjs";

const REPO = "melodic-software/claude-code-plugins";
const LANES = "melodic-automation-lanes[bot]";
const NOW = "2026-10-20T12:00:00Z";
const sha = (c) => c.repeat(40);
const BASE = sha("0");
const HEAD = sha("f");
const ENV = {
  REPOSITORY: REPO,
  RUN_ID: "500",
  RUN_SHA: HEAD,
  RUN_URL: `https://github.com/${REPO}/actions/runs/500`,
  RUN_WORKFLOW_ID: "77",
  RUN_CREATED: "2026-10-20T11:00:00Z",
};

const failedJob = (id, name) => ({ id, name, conclusion: "failure", steps: [{ name: "Run tests", conclusion: "failure" }] });

function world({ merges, head = { attempts: [[failedJob(1, "Test Node")], [failedJob(2, "Test Node")]] }, issues = [], comments = [], autoReverts = [], startAttempt }) {
  const writes = [];
  const runs = {
    500: { id: 500, head_sha: HEAD, run_attempt: head.attempts.length, status: "completed", conclusion: "failure", attempts: head.attempts },
  };
  const listed = [
    { id: 400, head_sha: BASE, head_branch: "main", event: "schedule", conclusion: "success", created_at: "2026-10-20T06:00:00Z", html_url: "base-run" },
  ];
  merges.forEach((m, i) => {
    if (m.run) {
      runs[m.run.id] = { ...m.run, head_sha: m.sha, run_attempt: m.run.attempts.length, status: "completed" };
      listed.push({
        id: m.run.id,
        head_sha: m.sha,
        head_branch: "main",
        event: "workflow_dispatch",
        conclusion: m.run.conclusion,
        run_attempt: m.run.attempts.length,
        status: "completed",
        created_at: `2026-10-20T0${7 + i}:00:00Z`,
        html_url: `run-${m.run.id}`,
      });
    }
  });
  let polls = 0;
  const call = async (method, path, body) => {
    if (method !== "GET") {
      writes.push({ method, path, body });
      return { number: 900 };
    }
    let m;
    if ((m = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/(\d+)$/.exec(path))) {
      const run = runs[m[1]];
      polls += 1;
      if (startAttempt && polls === 1) return { ...run, run_attempt: startAttempt, status: "completed" };
      return run;
    }
    if ((m = /\/actions\/runs\/(\d+)\/attempts\/(\d+)\/jobs/.exec(path))) {
      return { jobs: runs[m[1]].attempts[m[2] - 1] };
    }
    if ((m = /\/actions\/runs\/(\d+)\/attempts\/(\d+)$/.exec(path))) {
      return { conclusion: runs[m[1]].attempts.length > 1 || runs[m[1]].conclusion === "failure" ? "failure" : runs[m[1]].conclusion };
    }
    if (/\/check-runs\/\d+\/annotations/.test(path)) return [];
    if (/\/actions\/workflows\/77\/runs/.test(path)) return { workflow_runs: listed };
    if (path.includes(`/compare/${BASE}...${HEAD}`)) {
      let parent = BASE;
      return {
        commits: merges.map((x) => {
          const commit = { sha: x.sha, parents: [{ sha: parent }], commit: { message: x.message ?? `fix: change (#${x.number})`, committer: { date: "2026-10-20T09:00:00Z" } } };
          parent = x.sha;
          return commit;
        }),
      };
    }
    if ((m = /\/issues\/(\d+)\/timeline/.exec(path))) {
      const merge = merges.find((x) => String(x.number) === m[1]);
      return [{ event: "added_to_merge_queue", actor: { login: merge.by } }];
    }
    if ((m = /\/pulls\/(\d+)$/.exec(path))) {
      return { number: Number(m[1]), labels: [], merged_at: "2026-10-20T09:00:00Z" };
    }
    if (path.includes("labels=auto-revert")) return autoReverts;
    if ((m = /\/issues\/(\d+)\/comments/.exec(path))) return Array.isArray(comments) ? comments : (comments[m[1]] ?? []);
    if (path.includes("/issues?state=all&creator=")) return issues;
    throw new Error(`unexpected GET ${path}`);
  };
  return { call, writes };
}

const run = (env, w, over = {}) =>
  report(env, {
    call: w.call,
    sleep: async () => {},
    clock: () => NOW,
    loadConfig: () => ({ redMain: {}, agentIdentity: LANES }),
    revertApplies: () => true,
    ...over,
  });

const decisionOf = (body) => /decision=([a-z-]+) -->/.exec(body)?.[1];
const culpritOf = (body) => /culprit=([0-9a-f]{40}|none)/.exec(body)?.[1];

test("a single-merge range of a lane merge: the bot would auto-revert it, and only the log is written", async () => {
  const w = world({ merges: [{ sha: HEAD, number: 101, by: LANES }] });
  const result = await run(ENV, w);
  assert.equal(culpritOf(result.body), HEAD);
  assert.equal(decisionOf(result.body), "auto-revert");
  assert.deepEqual(
    w.writes.map((x) => `${x.method} ${x.path}`),
    [`POST /repos/${REPO}/issues`, `POST /repos/${REPO}/issues/900/comments`],
  );
  assert.equal(w.writes[0].body.type, "Task");
  assert.match(result.body, /git revert --no-edit f{40}/);
});

test("an owner merge pinned as the culprit fixes forward and plans no revert", async () => {
  const w = world({ merges: [{ sha: HEAD, number: 102, by: "kyle-sexton" }] });
  const result = await run(ENV, w);
  assert.equal(decisionOf(result.body), "fix-forward");
  assert.match(result.body, /The fix issues fix main forward/);
  assert.doesNotMatch(result.body, /The revert it would open|git revert|needs-human/);
});

test("under fail-forward a pinned lane merge fixes forward and the report plans no revert", async () => {
  const w = world({ merges: [{ sha: HEAD, number: 101, by: LANES }] });
  const result = await run(ENV, w, { loadConfig: () => ({ redMain: { remedy: "fail-forward" }, agentIdentity: LANES }) });
  assert.equal(culpritOf(result.body), HEAD);
  assert.equal(decisionOf(result.body), "fix-forward");
  assert.match(result.body, /Culprit: `f{40}`/);
  assert.match(result.body, /fail-forward/);
  assert.doesNotMatch(result.body, /The revert it would open|git revert/);
});

const confirmedRed = (id) => ({ id, conclusion: "failure", attempts: [[failedJob(id * 10, "Test Node")], [failedJob(id * 10 + 1, "Test Node")]] });

test("a mixed range: a lane merge pinned as the culprit may auto-revert past an owner merge", async () => {
  const w = world({
    merges: [
      { sha: sha("a"), number: 201, by: LANES, run: confirmedRed(41) },
      { sha: sha("b"), number: 202, by: "kyle-sexton" },
      { sha: HEAD, number: 203, by: LANES },
    ],
  });
  const result = await run(ENV, w);
  assert.equal(culpritOf(result.body), sha("a"));
  assert.equal(decisionOf(result.body), "auto-revert");
});

test("a mixed range whose pinned culprit is the owner's merge fixes forward", async () => {
  const w = world({
    merges: [
      { sha: sha("a"), number: 201, by: "kyle-sexton", run: confirmedRed(41) },
      { sha: HEAD, number: 203, by: LANES },
    ],
  });
  assert.equal(decisionOf((await run(ENV, w)).body), "fix-forward");
});

test("a range with no evidence run at its oldest merge pins no culprit and opens no revert", async () => {
  const w = world({
    merges: [
      { sha: sha("a"), number: 201, by: LANES },
      { sha: HEAD, number: 203, by: LANES },
    ],
  });
  const result = await run(ENV, w);
  assert.equal(culpritOf(result.body), "none");
  assert.doesNotMatch(result.body, /The revert it would open/);
});

function unconfirmedWorld(options) {
  const w = world({ ...options, head: { attempts: [[failedJob(1, "Test Node")], []] } });
  const inner = w.call;
  w.reads = [];
  w.call = async (method, path, body) => {
    if (method === "GET") w.reads.push(path);
    const value = await inner(method, path, body);
    return /\/actions\/runs\/500$/.test(path) ? { ...value, conclusion: "success" } : value;
  };
  return w;
}

test("a re-run that passed is no confirmed red: nothing is written", async () => {
  const w = unconfirmedWorld({ merges: [{ sha: HEAD, number: 101, by: LANES }] });
  const result = await run(ENV, w);
  assert.equal(result.posted, false);
  assert.deepEqual(w.writes, []);
});

test("the job waits for the re-run a later pr-merge run starts", async () => {
  let slept = 0;
  const w = world({ merges: [{ sha: HEAD, number: 101, by: LANES }], startAttempt: 1 });
  const result = await run(ENV, w, { sleep: async () => { slept += 1; } });
  assert.equal(slept, 1);
  assert.equal(decisionOf(result.body), "auto-revert");
});

const BOT = { login: "github-actions[bot]", id: 41898282 };
const LOG = { number: 77, state: "open", user: BOT, body: "<!-- red-main-revert-log -->\n\nlog" };
const logged = (culprit, decision, at, runId = 1, user = BOT) => ({
  user,
  created_at: at,
  body: `<!-- red-main-report run=${runId} attempt=2 culprit=${culprit} decision=${decision} -->\n\nreport`,
});

test("a run and attempt already in the log is not reported twice", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [logged(HEAD, "auto-revert", "2026-10-20T11:30:00Z", 500)],
  });
  const result = await run(ENV, w);
  assert.equal(result.posted, false);
  assert.deepEqual(w.writes, []);
});

test("a human decision already in the log for a run and attempt is not reported twice", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [logged(HEAD, "human", "2026-10-20T11:30:00Z", 500)],
  });
  const result = await run(ENV, w);
  assert.equal(result.posted, false);
  assert.deepEqual(w.writes, []);
});

test("a fix-forward decision already in the log for a run and attempt is not reported twice", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [logged(HEAD, "fix-forward", "2026-10-20T11:30:00Z", 500)],
  });
  const result = await run(ENV, w);
  assert.equal(result.posted, false);
  assert.deepEqual(w.writes, []);
});

test("three auto-revert decisions in the last day reach the cap, and the next culprit fixes forward", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [
      logged(sha("1"), "auto-revert", "2026-10-20T01:00:00Z", 11),
      logged(sha("2"), "auto-revert", "2026-10-20T02:00:00Z", 12),
      logged(sha("3"), "auto-revert", "2026-10-20T03:00:00Z", 13),
    ],
  });
  const result = await run(ENV, w);
  assert.equal(decisionOf(result.body), "fix-forward");
  assert.deepEqual(w.writes.map((x) => x.path), [`/repos/${REPO}/issues/77/comments`]);
});

test("a decision older than a day does not count against the cap", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [
      logged(sha("1"), "auto-revert", "2026-10-19T01:00:00Z", 11),
      logged(sha("2"), "auto-revert", "2026-10-19T02:00:00Z", 12),
      logged(sha("3"), "auto-revert", "2026-10-19T03:00:00Z", 13),
    ],
  });
  assert.equal(decisionOf((await run(ENV, w)).body), "auto-revert");
});

test("an open canary record on a merge in the range is a suspected platform fault", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [{ number: 12, state: "open", user: BOT, body:`<!-- babysit-merge-demotion sha=${HEAD} signal=canary -->\n\ncanary` }],
  });
  const result = await run(ENV, w);
  assert.equal(decisionOf(result.body), "fix-forward");
  assert.match(result.body, /platform fault/);
});

test("a revert of a revert is never auto-reverted", async () => {
  const w = world({ merges: [{ sha: HEAD, number: 104, by: LANES, message: "revert: fix(x): y (#104)" }] });
  assert.equal(decisionOf((await run(ENV, w)).body), "fix-forward");
});

test("the culprit's age is read after the wait for the re-run, not before it", async () => {
  let minutes = 0;
  const start = Date.parse("2026-10-20T12:00:00Z");
  const w = world({ merges: [{ sha: HEAD, number: 101, by: LANES }], startAttempt: 1 });
  w.call = ((inner) => async (method, path, body) => {
    const value = await inner(method, path, body);
    return /\/pulls\/101$/.test(path) ? { ...value, merged_at: "2026-10-19T12:20:00Z" } : value;
  })(w.call);
  const result = await run(ENV, w, {
    sleep: async () => {
      minutes += 30;
    },
    clock: () => new Date(start + minutes * 60_000).toISOString(),
  });
  assert.equal(decisionOf(result.body), "fix-forward");
  assert.match(result.body, /past max-culprit-age-hours/);
});

test("a newer issue carrying the log marker is not the log, so its decisions neither fill the cap nor take the report", async () => {
  const decoy = { number: 99, state: "open", user: BOT, body: "<!-- red-main-revert-log -->\n\ndecoy" };
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [decoy, LOG],
    comments: {
      99: [
        logged(sha("1"), "auto-revert", "2026-10-20T01:00:00Z", 11),
        logged(sha("2"), "auto-revert", "2026-10-20T02:00:00Z", 12),
        logged(sha("3"), "auto-revert", "2026-10-20T03:00:00Z", 13),
      ],
    },
  });
  const result = await run(ENV, w);
  assert.equal(decisionOf(result.body), "auto-revert");
  assert.deepEqual(w.writes.map((x) => x.path), [`/repos/${REPO}/issues/77/comments`]);
});

test("a marker comment from an account other than github-actions[bot]'s id does not count against the cap", async () => {
  const other = { login: "github-actions[bot]", id: 1 };
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [
      logged(sha("1"), "auto-revert", "2026-10-20T01:00:00Z", 11, other),
      logged(sha("2"), "auto-revert", "2026-10-20T02:00:00Z", 12, other),
      logged(sha("3"), "auto-revert", "2026-10-20T03:00:00Z", 13, other),
    ],
  });
  assert.equal(decisionOf((await run(ENV, w)).body), "auto-revert");
});

const midRangeRed = () => [
  { sha: sha("a"), number: 201, by: LANES, run: confirmedRed(41) },
  { sha: HEAD, number: 203, by: LANES },
];

test("a red full run since the last green one with no report on the log is named in the next report", async () => {
  const w = world({ merges: midRangeRed(), issues: [LOG], comments: [] });
  const result = await run(ENV, w);
  assert.match(result.body, /no report on this log/);
  assert.match(result.body, /run-41 at `a{12}`/);
});

test("a red full run the log already reports is not named again", async () => {
  const w = world({
    merges: midRangeRed(),
    issues: [LOG],
    comments: [logged(sha("a"), "auto-revert", "2026-10-20T07:30:00Z", 41)],
  });
  assert.doesNotMatch((await run(ENV, w)).body, /no report on this log/);
});

const noteOn = (write) => {
  assert.equal(write.method, "POST");
  assert.match(write.path, /\/issues\/77\/comments$/);
  return write.body.body;
};

test("the unconfirmed return notes each unreported red on the log, under a marker that is neither a report nor the log's", async () => {
  const w = unconfirmedWorld({ merges: midRangeRed(), issues: [LOG], comments: [] });
  const result = await run(ENV, w);
  assert.equal(result.posted, false);
  assert.equal(w.writes.length, 1);
  const note = noteOn(w.writes[0]);
  assert.match(note, /run-41 at `a{12}`/);
  const first = note.split("\n")[0];
  assert.equal(MARKER_PATTERN.exec(first), null);
  assert.notEqual(first, LOG_MARKER);
  assert.match(result.summary, /not confirmed/);
  assert.match(result.summary, /noted 1 unreported red .*#77/i);
});

test("the unconfirmed return posts nothing and reads no issue when no red is unreported", async () => {
  const w = unconfirmedWorld({ merges: [{ sha: HEAD, number: 101, by: LANES }], issues: [LOG] });
  const result = await run(ENV, w);
  assert.deepEqual(w.writes, []);
  assert.doesNotMatch(result.summary, /noted/i);
  assert.equal(w.reads.filter((path) => /\/issues/.test(path)).length, 0);
});

test("the unconfirmed return does not note a red the log already reports", async () => {
  const w = unconfirmedWorld({
    merges: midRangeRed(),
    issues: [LOG],
    comments: [logged(sha("a"), "auto-revert", "2026-10-20T07:30:00Z", 41)],
  });
  await run(ENV, w);
  assert.deepEqual(w.writes, []);
});

test("with no log issue yet the unconfirmed return creates none, and its summary names the reds", async () => {
  const w = unconfirmedWorld({ merges: midRangeRed(), issues: [] });
  const result = await run(ENV, w);
  assert.deepEqual(w.writes, []);
  assert.match(result.summary, /not confirmed/);
  assert.match(result.summary, /no log issue/i);
  assert.match(result.summary, /run-41/);
});

test("the already-reports return notes each unreported red on the log", async () => {
  const w = world({
    merges: midRangeRed(),
    issues: [LOG],
    comments: [logged(HEAD, "auto-revert", "2026-10-20T11:30:00Z", 500)],
  });
  const result = await run(ENV, w);
  assert.equal(result.posted, false);
  assert.equal(w.writes.length, 1);
  assert.match(noteOn(w.writes[0]), /run-41 at `a{12}`/);
  assert.equal(MARKER_PATTERN.exec(noteOn(w.writes[0]).split("\n")[0]), null);
  assert.match(result.summary, /already reports/);
  assert.match(result.summary, /noted 1 unreported red .*#77/i);
});

test("a note is no report: its run stays unreported and unlogged, and it neither fills the cap nor names a culprit", async () => {
  const first = unconfirmedWorld({ merges: midRangeRed(), issues: [LOG], comments: [] });
  await run(ENV, first);
  const note = { user: BOT, created_at: "2026-10-20T11:30:00Z", body: noteOn(first.writes[0]) };

  const again = unconfirmedWorld({ merges: midRangeRed(), issues: [LOG], comments: [note] });
  await run(ENV, again);
  assert.match(noteOn(again.writes[0]), /run-41 at `a{12}`/);

  const w = world({
    merges: midRangeRed(),
    issues: [LOG],
    comments: [logged(sha("b"), "auto-revert", "2026-10-20T10:00:00Z", 1), logged(sha("c"), "auto-revert", "2026-10-20T10:30:00Z", 2), note],
  });
  const result = await run(ENV, w);
  assert.equal(result.posted, true, "the note's run is not already reported");
  assert.match(result.body, /run-41 at `a{12}`/);
  assert.equal(decisionOf(result.body), "auto-revert", "two decisions and a note stay under the cap of three");
});

test("main reads .github/lane-config.json under BASE_PATH", (t) => {
  const base = mkdtempSync(join(tmpdir(), "report-base-"));
  t.after(() => rmSync(base, { recursive: true, force: true }));
  mkdirSync(join(base, ".github"), { recursive: true });
  writeFileSync(join(base, ".github/lane-config.json"), "{ invalid json");
  const run = spawnSync(process.execPath, [fileURLToPath(new URL("./report.mjs", import.meta.url))], {
    env: { BASE_PATH: base, REPOSITORY: REPO, RUN_SHA: "a".repeat(40), RUN_ID: "41", RUN_CREATED: "2026-10-21T12:00:00Z" },
    encoding: "utf8",
  });
  assert.equal(run.status, 1, run.stderr);
  assert.match(run.stdout.trim(), /^::error::/, run.stdout);
});

test("with dry-run true, report stays strictly report-only and never invokes executeRevert", async () => {
  let executed = 0;
  const w = world({ merges: [{ sha: HEAD, number: 101, by: LANES }], issues: [LOG] });
  const result = await run(ENV, w, {
    loadConfig: () => ({ redMain: { "dry-run": true }, agentIdentity: LANES }),
    executeRevert: async () => {
      executed += 1;
      return { status: "opened", prNumber: 901, prUrl: "https://example.test/pull/901" };
    },
  });
  assert.equal(executed, 0);
  assert.equal(result.revertPlan, null);
  assert.match(result.body, /Mode: dry-run;/);
});

test("with dry-run false, report builds structured split-job revertPlan and runs executeRevert when supplied", async (t) => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [
      LOG,
      { number: 42, state: "open", user: BOT, body: `<!-- babysit-merge-demotion sha=${HEAD} signal=schedule -->\n\nrecord` },
    ],
  });
  let receivedPlan = null;
  const result = await run(ENV, w, {
    loadConfig: () => ({ redMain: { "dry-run": false }, agentIdentity: LANES }),
    executeRevert: async (plan) => {
      receivedPlan = plan;
      return { status: "opened", prNumber: 901, prUrl: `https://github.com/${REPO}/pull/901` };
    },
  });
  assert.equal(result.posted, true);
  assert.ok(result.revertPlan);
  assert.equal(result.revertPlan.shouldRevert, true);
  assert.equal(result.revertPlan.culpritSha, HEAD);
  assert.equal(result.revertPlan.branch, `red-main-revert/${HEAD.slice(0, 12)}`);
  assert.equal(result.revertPlan.logNumber, 77);
  assert.equal(result.revertPlan.recordNumber, 42);
  assert.match(result.revertPlan.prBody, /^Refs: #42$/m);
  assert.equal(receivedPlan.branch, `red-main-revert/${HEAD.slice(0, 12)}`);
  assert.match(result.body, /Mode: live auto-revert;/);
  assert.match(result.body, /#901/);

  const tmp = mkdtempSync(join(tmpdir(), "report-outputs-"));
  t.after(() => rmSync(tmp, { recursive: true, force: true }));
  const outFile = join(tmp, "github-output");
  const outDir = join(tmp, "revert-out");
  writeFileSync(outFile, "");
  writeReportOutputs(result, { GITHUB_OUTPUT: outFile, REVERT_OUT_DIR: outDir });
  const text = readFileSync(outFile, "utf8");
  assert.match(text, /^should-revert=true$/m);
  assert.match(text, new RegExp(`^culprit-sha=${HEAD}$`, "m"));
  assert.match(text, /^log-number=77$/m);
  assert.match(readFileSync(join(outDir, "revert-body.md"), "utf8"), /^Refs: #42$/m);
  assert.match(readFileSync(join(outDir, "revert-commit-message.txt"), "utf8"), /This reverts commit/);
});

test("revertsToday deduplicates a culprit present in both ownReverts and log decisions", async () => {
  const w = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    comments: [
      logged(sha("1"), "auto-revert", "2026-10-20T01:00:00Z", 11),
      logged(sha("2"), "auto-revert", "2026-10-20T02:00:00Z", 12),
    ],
    autoReverts: [
      { number: 301, pull_request: {}, user: { login: LANES }, created_at: "2026-10-20T01:01:00Z", body: revertMarker(sha("1")) },
      { number: 302, pull_request: {}, user: { login: LANES }, created_at: "2026-10-20T02:01:00Z", body: revertMarker(sha("2")) },
    ],
  });
  const result = await run(ENV, w, { loadConfig: () => ({ redMain: { "dry-run": false }, agentIdentity: LANES }) });
  assert.equal(decisionOf(result.body), "auto-revert", "two deduplicated reverts stay under daily-cap 3");
});

test("an existing bot auto-revert PR carrying the culprit marker prevents duplicate revert PR creation, while a spoofed non-bot PR does not", async () => {
  const spoofed = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    autoReverts: [
      { number: 305, pull_request: {}, user: { login: "someone-else" }, created_at: "2026-10-20T10:00:00Z", body: `PR\n${revertMarker(HEAD)}` },
    ],
  });
  const spoofedResult = await run(ENV, spoofed, { loadConfig: () => ({ redMain: { "dry-run": false }, agentIdentity: LANES }) });
  assert.equal(decisionOf(spoofedResult.body), "auto-revert");

  const botOwned = world({
    merges: [{ sha: HEAD, number: 101, by: LANES }],
    issues: [LOG],
    autoReverts: [
      { number: 306, pull_request: {}, user: { login: LANES }, created_at: "2026-10-20T10:00:00Z", body: `PR\n${revertMarker(HEAD)}` },
    ],
  });
  const botResult = await run(ENV, botOwned, { loadConfig: () => ({ redMain: { "dry-run": false }, agentIdentity: LANES }) });
  assert.equal(decisionOf(botResult.body), "fix-forward");
  assert.equal(botResult.revertPlan, null);
});

test("rollback failure falls back to escalation comment on the log issue", async () => {
  const w = world({ merges: [{ sha: HEAD, number: 101, by: LANES }], issues: [LOG] });
  const result = await run(ENV, w, {
    loadConfig: () => ({ redMain: { "dry-run": false }, agentIdentity: LANES }),
    executeRevert: async () => {
      throw new Error("broker returned 403");
    },
  });
  assert.equal(result.posted, true);
  assert.equal(result.execution.status, "failed");
  assert.match(result.body, /failed/i);
  assert.match(result.body, /broker returned 403/);
  const escalation = w.writes.find((x) => x.path === `/repos/${REPO}/issues/77/comments` && x.body.body.includes("<!-- red-main-revert-failed"));
  assert.ok(escalation, "expected escalation comment on log issue");
  assert.match(escalation.body.body, /broker returned 403/);
});
