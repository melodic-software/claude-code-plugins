// test-scope: .github/workflows/*.yml
// test-scope: .github/scripts/maintenance-reconcile-lost-runs/fixtures/*
import assert from "node:assert/strict";
import { readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { createGitHub, GitHubError } from "../lib/github-client.mjs";
import { createRateLimitLatch, RateLimitStop } from "../../actions/log-api-budget/rate-guard.mjs";
import { deferResets, stopRecordLine } from "../../actions/check-kill-switch/stop-record.mjs";
import { CI_WORKFLOWS, DEFER_MAX, DEFER_STEP, RECORD_SLOTS, FLOOR_NOTE, floorNoted, floorReset, RATE_STEP, RATE_WRITE_STEP, RATER, RATER_LEGS, RATER_RESOLVE_STEP, RATER_SWITCH_STEP, RECORDED_LANES, GITHUB_STATUS_URL, JUDGE_PREDECESSOR, JUDGE_STEP, KILL_SWITCH_NOTE, LANE_RUN_PAGES, LANE_TRIGGERS, main, NPM_STATUS_URL, MISSING_REVIEW_NOTE, onlyReviewStopsNoted, PENDING_BACKOFF_MINUTES, PENDING_REVIEW_NOTE, pendingReviewNoted, prefilterSpec, RATE_HELD_NOTE, REVIEW_JOB_PREFIXES, REVIEW_STEP, REVIEW_STOP_NOTE, REVIEW_STOP_STEP, REVIEW_SWITCHES, reviewStopped, reviewStopsAmidGateNotes, SETTLED_VERSION, TOO_OLD_DAYS, TRUNCATED_STEPS, UPSTREAM_STOP_STEP, VERDICT_STOP_STEP, WRITE_STEP } from "./reconcile.mjs";
import { switchHold } from "../pr-merge/merge-holds.mjs";
import { listCommits } from "../lib/trusted-actors.fixtures.mjs";
import { tempDir } from "../../../lib/test-tmp.mjs";

const REPO = "melodic-software/claude-code-plugins";
const NOW = Date.parse("2026-10-19T20:00:00Z");
const STATUS = JSON.parse(readFileSync(new URL("./fixtures/components.json", import.meta.url), "utf8"));
const CHECKS = ".github/workflows/pr-require-checks.yml";
const WINDOWS = ".github/workflows/pr-test-platforms.yml";
const REVIEW = ".github/workflows/pr-review-hosted.yml";
const VERIFY = ".github/workflows/pr-verify.yml";
const MAIN_REVIEW = ".github/workflows/pr-review-main.yml";
const MAIN_TIP = "e".repeat(40);
const sha = (n) => String(n).padStart(40, "0");

const fixture = (name) => JSON.parse(readFileSync(new URL(`./fixtures/${name}`, import.meta.url), "utf8"));
const NPM_DOWN = fixture("npm-status.json");
const GITHUB_OK = fixture("github-status.json");
const NPM_OK = { ...NPM_DOWN, status: { indicator: "none", description: "All Systems Operational" } };
const UPSTREAM_OK = { [NPM_STATUS_URL]: NPM_OK, [GITHUB_STATUS_URL]: GITHUB_OK };
const MIXED_JOBS = fixture("jobs-39710654665.json").jobs;
const INFRA_JOBS = MIXED_JOBS.filter((j) => j.name !== "lint-shell");

const statusWith = (actions) => ({
  ...STATUS,
  components: STATUS.components.map((c) => (c.name === "Actions" ? { ...c, status: actions } : c)),
});
const pr = (number, { draft = false, repo = REPO, autoMerge = null } = {}) => ({
  number,
  state: "open",
  draft,
  auto_merge: autoMerge,
  base: { ref: "main" },
  head: { sha: sha(number), ref: `fix/${number}`, repo: { full_name: repo } },
});
const run = (id, head, { path = CHECKS, conclusion = "cancelled", status = "completed", attempt = 1, created = "2026-10-19T18:59:43Z", updated = created, event = "pull_request", jobs } = {}) => ({
  id,
  path,
  event,
  status,
  conclusion: status === "completed" ? conclusion : null,
  run_attempt: attempt,
  workflow_id: path.length,
  head_sha: head,
  created_at: created,
  updated_at: updated,
  head_repository: { full_name: REPO },
  jobs,
});

function fakeGitHub({ pulls, runs = [], fail = {}, statuses = {} }) {
  const calls = [];
  const byId = new Map(runs.map((r) => [r.id, r]));
  const github = async (method, path) => {
    calls.push(`${method} ${path}`);
    if (fail[`${method} ${path}`]) {
      throw fail[`${method} ${path}`];
    }
    if (method === "GET" && path.startsWith(`/repos/${REPO}/pulls?`)) {
      return path.includes("page=1") ? pulls : [];
    }
    const pull = /^\/repos\/[^/]+\/[^/]+\/pulls\/([0-9]+)$/.exec(path);
    if (method === "GET" && pull) {
      return pulls.find((p) => p.number === Number(pull[1]));
    }
    const listing = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\?head_sha=([0-9a-f]{40})&per_page=100$/.exec(path);
    if (method === "GET" && listing) {
      const found = runs.filter((r) => r.head_sha === listing[1]);
      return { total_count: found.length, workflow_runs: found };
    }
    const byWorkflow = /^\/repos\/[^/]+\/[^/]+\/actions\/workflows\/([a-z0-9-]+\.yml)\/runs\?created=(?:%3E%3D)?([0-9-]+T[0-9]{2}%3A[0-9]{2}%3A[0-9]{2}Z)(?:\.\.([0-9-]+T[0-9]{2}%3A[0-9]{2}%3A[0-9]{2}Z))?(?:&status=([a-z_]+))?&per_page=100(?:&page=([0-9]+))?$/.exec(path);
    if (method === "GET" && byWorkflow) {
      const [, file, from, to, status, at] = byWorkflow;
      const found = runs.filter(
        (r) =>
          r.path === `.github/workflows/${file}` &&
          Date.parse(r.created_at) >= Date.parse(decodeURIComponent(from)) &&
          (to === undefined || Date.parse(r.created_at) <= Date.parse(decodeURIComponent(to))) &&
          (status === undefined || r.status === status || r.conclusion === status),
      );
      const page = Number(at ?? 1);
      return { total_count: found.length, workflow_runs: found.slice((page - 1) * 100, page * 100) };
    }
    const byStatus = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\?created=%3E%3D2026-10-18T20%3A00%3A00Z&status=([a-z_]+)&per_page=100$/.exec(path);
    if (method === "GET" && byStatus) {
      const found = runs.filter((r) => r.status === byStatus[1] || r.conclusion === byStatus[1]);
      return { total_count: found.length, workflow_runs: found.slice(0, 100) };
    }
    const jobs = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)\/attempts\/1\/jobs\?per_page=100$/.exec(path);
    if (method === "GET" && jobs) {
      const found = byId.get(Number(jobs[1]))?.jobs ?? [];
      return { total_count: byId.get(Number(jobs[1]))?.jobsTotal ?? found.length, jobs: found };
    }
    const latest = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)\/jobs\?filter=latest&per_page=100$/.exec(path);
    if (method === "GET" && latest) {
      const ready = [{ id: 1, name: "ci-status", conclusion: "success", steps: [{ name: "Note a draft", conclusion: "skipped" }] }];
      const found = byId.get(Number(latest[1]))?.jobs ?? ready;
      return { total_count: found.length, jobs: found };
    }
    const notes = /^\/repos\/[^/]+\/[^/]+\/check-runs\/([0-9]+)\/annotations\?per_page=100$/.exec(path);
    if (method === "GET" && notes) {
      return runs.flatMap((r) => r.jobs ?? []).find((j) => j.id === Number(notes[1]))?.notes ?? [];
    }
    const listed = /^\/repos\/[^/]+\/[^/]+\/commits\/([0-9a-f]{40})\/statuses\?per_page=100&page=([0-9]+)$/.exec(path);
    if (method === "GET" && listed) {
      return (statuses[listed[1]] ?? []).slice((Number(listed[2]) - 1) * 100, Number(listed[2]) * 100);
    }
    const one = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)(\/rerun|\/rerun-failed-jobs)?$/.exec(path);
    if (one && method === "GET") {
      return byId.get(Number(one[1]));
    }
    if (one && method === "POST" && one[2]) {
      return {};
    }
    throw new Error(`unexpected call ${method} ${path}`);
  };
  return { github, calls };
}

const LAST_PASS = { id: 900, path: ".github/workflows/maintenance-reconcile-lost-runs.yml", event: "schedule", head_branch: "main" };
const CARRY_ARTIFACT = 4242;
async function reconcile({ pulls, runs, status = STATUS, upstream = UPSTREAM_OK, env = {}, fail, statuses, github: wrap = (g) => g, carry, carryRuns = [], download, now = NOW } = {}) {
  const { github, calls } = fakeGitHub({ pulls, runs, fail, statuses });
  const sleeps = [];
  const order = [];
  const tracked = wrap(async (method, path, body) => {
    order.push(method === "GET" ? "read" : "write");
    if (carry !== undefined && path === `/repos/${REPO}/actions/workflows/maintenance-reconcile-lost-runs.yml/runs?branch=main&exclude_pull_requests=true&per_page=100&page=1`) {
      calls.push(`${method} ${path}`);
      return { workflow_runs: carry === null ? [] : [...carryRuns, LAST_PASS] };
    }
    const artifacts = /^\/repos\/[^/]+\/[^/]+\/actions\/runs\/([0-9]+)\/artifacts\?per_page=100$/.exec(path);
    if (carry !== undefined && artifacts) {
      calls.push(`${method} ${path}`);
      return { total_count: 1, artifacts: [{ id: CARRY_ARTIFACT, name: "reconcile-settled-runs", expired: false }] };
    }
    return github(method, path, body);
  });
  const dir = tempDir("reconcile-");
  try {
    const files = {
      PLAN_PATH: path.join(dir, "plan.json"),
      RECORD_PATH: path.join(dir, "record.json"),
      GITHUB_OUTPUT: path.join(dir, "output"),
    };
    writeFileSync(files.GITHUB_OUTPUT, "");
    if (carry !== undefined) {
      files.SETTLED_PATH = path.join(dir, "settled.json");
    }
    const step = (mode) =>
      main({
        env: { GITHUB_REPOSITORY: REPO, KILL_SWITCH: "proceed", ...files, ...env, MODE: mode },
        github: tracked,
        fetchStatus: async (url) => {
          const page = upstream[url] ?? status;
          if (page instanceof Error) {
            throw page;
          }
          return page;
        },
        sleep: async (ms) => {
          sleeps.push(ms);
          order.push(`sleep ${ms}`);
        },
        now,
        download:
          download ??
          ((id) => {
            assert.equal(id, CARRY_ARTIFACT, "the carry is downloaded by the artifact id its listing gave");
            return carry;
          }),
      });
    const planCode = await step("plan");
    const planWrites = calls.filter((c) => c.startsWith("POST ")).length;
    const outputs = Object.fromEntries(
      [...readFileSync(files.GITHUB_OUTPUT, "utf8").matchAll(/^([a-z0-9-]+)<<(\S+)\n([^\n]*)\n\2$/gm)].map((m) => [m[1], m[3]]),
    );
    const code = planCode === 0 ? await step("act") : planCode;
    const posted = (suffix) => calls.filter((c) => c.startsWith("POST ") && c.endsWith(suffix)).map((c) => Number(/runs\/([0-9]+)\//.exec(c)[1]));
    const reruns = posted("/rerun");
    const failedJobReruns = posted("/rerun-failed-jobs");
    const settled = files.SETTLED_PATH ? JSON.parse(readFileSync(files.SETTLED_PATH, "utf8")) : undefined;
    return { code, planCode, planWrites, outputs, calls, reruns, failedJobReruns, sleeps, order, settled };
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const verifyJob = (judgeConclusion = null) => [
  {
    name: "verify",
    status: "completed",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: "Check the trigger", status: "completed", conclusion: judgeConclusion === null ? "cancelled" : "success" },
      { name: "Judge the pull request", status: "completed", conclusion: judgeConclusion ?? "skipped" },
      { name: "Upload the verdict", status: "completed", conclusion: "skipped" },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
  },
];
const verifyRun = (id, opts = {}) => ({ ...run(id, MAIN_TIP, { path: VERIFY, event: "workflow_run", ...opts }), head_branch: "main", jobs: verifyJob() });
const records = (outputs) => [outputs["record-1"], outputs["record-2"], outputs["record-3"]];

test("a cancelled CI run on a PR's head is re-run once", async () => {
  const { code, reruns } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))] });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [101]);
});

test("a fork's newer run at the same head SHA is not re-run and does not hide the head's own run", async () => {
  const fork = (id, opts) => ({ ...run(id, sha(1), { created: "2026-10-19T19:10:00Z", ...opts }), head_repository: { full_name: "someone/claude-code-plugins" } });
  for (const [what, forkRun, own, expected] of [
    ["a lost fork run", fork(102), run(101, sha(1)), { reruns: [101], failedJobReruns: [] }],
    ["a passed fork run", fork(102, { conclusion: "success" }), run(101, sha(1)), { reruns: [101], failedJobReruns: [] }],
    [
      "a fork run going at attempt 2",
      fork(102, { status: "in_progress", attempt: 2 }),
      run(101, sha(1), { conclusion: "failure", jobs: INFRA_JOBS, updated: "2026-10-19T19:30:00Z" }),
      { reruns: [], failedJobReruns: [101] },
    ],
  ]) {
    const { code, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [own, forkRun] });
    assert.equal(code, 0, what);
    assert.deepEqual({ reruns, failedJobReruns }, expected, what);
  }
});

test("timed_out and startup_failure count as lost; failure does not", async () => {
  const { reruns } = await reconcile({
    pulls: [pr(1), pr(2), pr(3)],
    runs: [run(101, sha(1), { conclusion: "timed_out" }), run(102, sha(2), { conclusion: "startup_failure" }), run(103, sha(3), { conclusion: "failure" })],
  });
  assert.deepEqual(reruns.sort(), [101, 102]);
});

test("a run already re-fired is not re-fired again", async () => {
  const { reruns, calls } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1), { attempt: 2 })] });
  assert.deepEqual(reruns, []);
  assert.equal(calls.filter((c) => c.startsWith("POST ")).length, 0);
});

test("a CI run lost again at attempt 2 is named in the summary, not re-run", async () => {
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const { code, reruns } = await reconcile({ pulls: [pr(1)], runs: [run(40118648493, sha(1), { attempt: 2 })], env: { GITHUB_STEP_SUMMARY: summary } });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.match(
      readFileSync(summary, "utf8"),
      /#1: run 40118648493 \(\.github\/workflows\/pr-require-checks\.yml\) ended cancelled again at attempt 2; not re-run: fix-ci takes a job past its time limit, any other cause waits for a push or a person's re-run/,
    );
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const rerunSinceListing = (id) => (github) => async (method, apiPath, body) => {
  if (method === "GET" && apiPath.endsWith(`/actions/runs/${id}`)) {
    const listed = await github(method, apiPath, body);
    return { ...listed, run_attempt: 2, status: "queued", conclusion: null };
  }
  return github(method, apiPath, body);
};

test("a run re-fired between the listing and the write is left alone", async () => {
  const { code, calls, reruns } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))], github: rerunSinceListing(101) });
  assert.equal(code, 0);
  assert.equal(calls.filter((c) => c.endsWith("/actions/runs/101")).length, 1);
  assert.deepEqual(reruns, []);
});

test("a degraded Actions status produces no dispatch and reads nothing from GitHub", async () => {
  for (const actions of ["degraded_performance", "partial_outage", "major_outage", "under_maintenance"]) {
    const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))], status: statusWith(actions) });
    assert.equal(code, 0, actions);
    assert.deepEqual(calls, [], actions);
  }
});

test("an unreadable status page, or one with no Actions component, produces no dispatch", async () => {
  const noActions = { ...STATUS, components: STATUS.components.filter((c) => c.name !== "Actions") };
  for (const status of [new Error("fetch failed"), noActions, { components: "x" }, null]) {
    const { calls } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))], status });
    assert.deepEqual(calls, []);
  }
});

test("the kill switch stops the run before any read", async () => {
  const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))], env: { KILL_SWITCH: "" } });
  assert.equal(code, 0);
  assert.deepEqual(calls, []);
});

test("a newer run of the same workflow on the head means nothing was lost", async () => {
  const { reruns } = await reconcile({
    pulls: [pr(1)],
    runs: [run(101, sha(1)), run(102, sha(1), { conclusion: "success", created: "2026-10-19T19:10:00Z" })],
  });
  assert.deepEqual(reruns, []);
});

test("each lost CI workflow on the head is re-run, and other workflows do not hide them", async () => {
  const { reruns } = await reconcile({
    pulls: [pr(1)],
    runs: [run(101, sha(1)), run(102, sha(1), { path: WINDOWS, conclusion: "timed_out" }), run(103, sha(1), { path: REVIEW, conclusion: "success", created: "2026-10-19T19:30:00Z" })],
  });
  assert.deepEqual(reruns.sort(), [101, 102]);
});

test("a lost lane run is reported, not re-run", async () => {
  const { reruns, code } = await reconcile({ pulls: [pr(1)], runs: [run(103, sha(1), { path: REVIEW })] });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
});

test("draft PRs, fork PRs and runs older than the lookback are left alone", async () => {
  const { reruns } = await reconcile({
    pulls: [pr(1, { draft: true }), pr(2, { repo: "someone/fork" }), pr(3)],
    runs: [run(101, sha(1)), run(102, sha(2)), run(103, sha(3), { created: "2026-10-17T19:00:00Z" })],
  });
  assert.deepEqual(reruns, []);
});

test("at most 3 PR CI sets are in flight, merge-critical PRs first", async () => {
  const pulls = [pr(1), pr(2), pr(4, { autoMerge: { merge_method: "squash" } }), pr(5), pr(7, { autoMerge: { merge_method: "squash" } }), pr(9)];
  const runs = [
    run(101, sha(1)),
    run(102, sha(2)),
    run(104, sha(4)),
    run(105, sha(5)),
    run(107, sha(7)),
    run(109, sha(9), { status: "in_progress", attempt: 2 }),
  ];
  const { reruns } = await reconcile({ pulls, runs });
  assert.deepEqual(reruns, [104, 107]);
});

test("mutating calls are at least 1 s apart", async () => {
  const { reruns, order } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [run(101, sha(1)), run(102, sha(1), { path: WINDOWS }), run(103, sha(2))],
  });
  assert.equal(reruns.length, 3);
  const writes = order.flatMap((step, i) => (step === "write" ? [i] : []));
  for (let k = 1; k < writes.length; k += 1) {
    const between = order.slice(writes[k - 1] + 1, writes[k]);
    const slept = between.filter((s) => s.startsWith("sleep ")).reduce((sum, s) => sum + Number(s.slice(6)), 0);
    assert.ok(slept >= 1000, `slept ${slept} ms between writes ${k - 1} and ${k}`);
  }
});

test("the first rate-limit error stops the run", async () => {
  const { code, calls } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [run(101, sha(1)), run(102, sha(2))],
    fail: { [`GET /repos/${REPO}/actions/runs?head_sha=${sha(1)}&per_page=100`]: new GitHubError(429, "rate limited") },
  });
  assert.equal(code, 1);
  assert.equal(calls.filter((c) => c.includes(`head_sha=${sha(2)}`)).length, 0);
  assert.equal(calls.filter((c) => c.startsWith("POST ")).length, 0);
});

test("a call the rate guard refuses stops the run without a request or a wait", async () => {
  const dir = tempDir("reconcile-stop-");
  try {
    const stopFile = path.join(dir, "stop");
    writeFileSync(stopFile, `* ${Math.floor(Date.now() / 1000) + 3600}\n`);
    const latch = createRateLimitLatch({ log: () => {}, fail: () => {}, limits: () => ({}), stopFile });
    let sent = 0;
    const { code, sleeps } = await reconcile({
      pulls: [pr(1)],
      runs: [run(101, sha(1))],
      github: () =>
        createGitHub({
          token: "t",
          apiUrl: "https://api.example",
          latch,
          fetchImpl: async () => {
            sent += 1;
            return Response.json({});
          },
        }),
    });
    assert.equal(code, 1);
    assert.equal(sent, 0);
    assert.deepEqual(sleeps, []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a refused re-run is reported and the rest go ahead", async () => {
  const { code, calls } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [run(101, sha(1)), run(102, sha(2))],
    fail: { [`POST /repos/${REPO}/actions/runs/101/rerun`]: new GitHubError(403, "cannot be rerun") },
  });
  assert.equal(code, 1);
  assert.ok(calls.includes(`POST /repos/${REPO}/actions/runs/102/rerun`));
});

test("a re-run GitHub accepts with its empty 201 response counts as done", async () => {
  const { code, reruns } = await reconcile({
    pulls: [pr(1)],
    runs: [run(101, sha(1))],
    github: (fake) =>
      createGitHub({
        token: "t",
        apiUrl: "https://api.example",
        fetchImpl: async (url, init) => {
          const answer = await fake(init.method, url.slice("https://api.example".length));
          return init.method === "POST" ? new Response(null, { status: 201 }) : Response.json(answer);
        },
      }),
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [101]);
});

test("a PR whose head moved, or that closed or went draft, after the listing is left alone", async () => {
  for (const now of [{ head: { ...pr(1).head, sha: sha(2) } }, { state: "closed" }, { draft: true }]) {
    const { code, reruns } = await reconcile({
      pulls: [pr(1)],
      runs: [run(101, sha(1))],
      github: (fake) => async (method, p, body) =>
        method === "GET" && p === `/repos/${REPO}/pulls/1` ? { ...pr(1), ...now } : fake(method, p, body),
    });
    assert.equal(code, 0, JSON.stringify(now));
    assert.deepEqual(reruns, [], JSON.stringify(now));
  }
});

test("a lost verify run is re-run after the plan names its record, and the plan writes nothing", async () => {
  const { code, planWrites, outputs, reruns } = await reconcile({ pulls: [pr(1)], runs: [verifyRun(201)] });
  assert.equal(code, 0);
  assert.equal(planWrites, 0);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
  assert.deepEqual(reruns, [201]);
});

test("a verify run already at attempt 2 is never re-run or recorded", async () => {
  const { outputs, reruns } = await reconcile({ pulls: [], runs: [verifyRun(201, { attempt: 2 })] });
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

test("a verify run re-run between the plan and the write is left alone", async () => {
  const { code, reruns } = await reconcile({ pulls: [], runs: [verifyRun(201)], github: rerunSinceListing(201) });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
});

test("verify runs that succeeded, are older than the lookback, or ran off main are left alone", async () => {
  const { reruns, outputs } = await reconcile({
    pulls: [],
    runs: [
      verifyRun(201, { conclusion: "success" }),
      verifyRun(203, { created: "2026-10-17T19:00:00Z" }),
      { ...verifyRun(204), head_branch: "fix/x" },
      verifyRun(205, { event: "workflow_dispatch" }),
    ],
  });
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

test("verify re-runs share the cap of 3 with PR CI sets, CI first, then the oldest verify run", async () => {
  const { reruns, outputs } = await reconcile({
    pulls: [pr(1)],
    runs: [
      run(101, sha(1)),
      verifyRun(209, { status: "in_progress", attempt: 2 }),
      verifyRun(202, { created: "2026-10-19T19:20:00Z" }),
      verifyRun(201, { created: "2026-10-19T19:10:00Z" }),
    ],
  });
  assert.deepEqual(reruns, [101, 201]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, `reconcile-rerun-201-2-${MAIN_TIP}`, ""]);
});

test("verify re-runs go before flake re-runs, oldest first, since nothing else re-runs them", async () => {
  const flake = (id, n) => failed(id, sha(n), { jobs: MIXED_JOBS, updated: "2026-10-19T19:00:00Z" });
  const { reruns, failedJobReruns, outputs } = await reconcile({
    pulls: [pr(1), pr(2), pr(3)],
    runs: [flake(101, 1), flake(102, 2), flake(103, 3), verifyRun(201, { created: "2026-10-19T19:10:00Z" }), verifyRun(202, { created: "2026-10-19T19:20:00Z" })],
  });
  assert.deepEqual(reruns, [201, 202]);
  assert.deepEqual(failedJobReruns, [101]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, `reconcile-rerun-202-2-${MAIN_TIP}`, `reconcile-rerun-101-2-${sha(1)}`]);
});

test("at most 3 verify runs are recorded and re-run in one run", async () => {
  const { reruns, outputs } = await reconcile({
    pulls: [],
    runs: [verifyRun(201), verifyRun(202), verifyRun(203), verifyRun(204)].map((r, i) => ({ ...r, created_at: `2026-10-19T19:0${i}:00Z` })),
  });
  assert.deepEqual(reruns, [201, 202, 203]);
  assert.deepEqual(records(outputs), [201, 202, 203].map((id) => `reconcile-rerun-${id}-2-${MAIN_TIP}`));
});

const verifyLegs = (file = "pr-verify.yml") => {
  const workflow = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
  const jobs = workflow.slice(workflow.search(/^jobs:$/m));
  return [...jobs.matchAll(/^ {2}([a-z][a-z0-9-]*):\n((?: {4,}.*\n|\s*\n)+)/gm)].map(([, name, body]) => ({ name, body })).filter(({ name }) => name !== "wake-pr-merge");
};
const legSteps = (body) => body.split(/^(?= {6}- name: )/m).filter((s) => s.startsWith("      - name: "));

const judgingLegs = () => {
  const jobs = verifyLegs();
  const legs = jobs.filter(({ body }) => /^ {8}id: judge$/m.test(body));
  for (const { name, body } of jobs.filter((job) => !legs.includes(job))) {
    assert.doesNotMatch(body, /run-claude-cli|secrets\./, name);
    for (const upload of legSteps(body).filter((s) => /uses: actions\/upload-artifact@/.test(s))) {
      assert.match(upload, /^ {10}name: \$\{\{ steps\.post\.outputs\.marker \}\}$/m, `${name} uploads only the re-post marker`);
    }
    for (const step of [JUDGE_STEP, JUDGE_PREDECESSOR, WRITE_STEP]) assert.ok(!legSteps(body).some((s) => s.startsWith(`      - name: ${step}\n`)), `${name}: ${step}`);
  }
  assert.equal(legs.length, 3);
  return legs;
};

test("pr-verify still names its judge step as the reconciler reads it, in every leg", () => {
  const legs = judgingLegs();
  for (const { name, body } of legs) {
    const steps = legSteps(body);
    const names = steps.map((s) => s.match(/^ {6}- name: (.+)$/m)[1]);
    const judge = steps.findIndex((s) => /^ {8}id: judge$/m.test(s));
    assert.ok(judge >= 0, name);
    assert.equal(names[judge], JUDGE_STEP, name);
    assert.equal(names[judge - 1], JUDGE_PREDECESSOR, name);
    assert.ok(judge < names.indexOf("Upload the verdict"), name);
    const writes = steps.filter((s) => s.startsWith(`      - name: ${WRITE_STEP}\n`));
    assert.equal(writes.length, 1, name);
    assert.match(writes[0], /\n[ ]+if: \$\{\{ !cancelled\(\) && \(steps\.chunk-fail\.outputs\.fail == 'true' \|\| /, name);
  }
});

test("pr-review-main still names its review and write steps as the reconciler reads them, and takes its record, in every review leg", () => {
  const callers = verifyLegs("pr-review-main.yml").filter(({ body }) => /uses: \.\/\.github\/workflows\/pr-review-main-leg\.yml\b/.test(body));
  assert.equal(callers.length, 3);
  const legs = verifyLegs("pr-review-main-leg.yml").filter(({ body }) => new RegExp(`^ {6}- name: ${REVIEW_STEP}$`, "m").test(body));
  assert.equal(legs.length, 1);
  for (const { name, body } of legs) {
    const steps = legSteps(body);
    const names = steps.map((s) => s.match(/^ {6}- name: (.+)$/m)[1]);
    const review = steps.findIndex((s) => /^ {8}id: review-1$/m.test(s));
    assert.equal(names[review], REVIEW_STEP, name);
    assert.equal(names[review - 1], JUDGE_PREDECESSOR, name);
    const writes = steps.filter((s) => s.startsWith(`      - name: ${WRITE_STEP}\n`));
    assert.equal(writes.length, 1, name);
    assert.match(writes[0], /\n[ ]+if: steps\.review-1\.outcome == 'success' && /, name);
    const trigger = steps.find((s) => s.startsWith("      - name: Check the trigger\n"));
    assert.match(trigger, /\n[ ]+reconciler-workflow: \.github\/workflows\/maintenance-reconcile-lost-runs\.yml\n/, name);
  }
});

test("a verify run lost during its judge step is recorded and re-run once", async () => {
  for (const conclusion of ["failure", "cancelled"]) {
    const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs: verifyJob(conclusion) }] });
    assert.equal(code, 0, conclusion);
    assert.deepEqual(reruns, [201], conclusion);
    assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""], conclusion);
  }
});

test("a verify run whose judge step lists success but whose verdict write was skipped is re-run once", async () => {
  const [job] = verifyJob("success");
  const steps = job.steps.flatMap((s) => (s.name === "Upload the verdict" ? [{ name: WRITE_STEP, status: "completed", conclusion: "skipped" }, s] : [s]));
  const { code, reruns, outputs } = await reconcile({
    pulls: [],
    runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: [{ ...job, conclusion: "failure", steps }] }],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
});

test("a verify run whose verdict write started is held with its reason, not re-run, even when the upload failed", async () => {
  const [job] = verifyJob("success");
  const steps = job.steps.flatMap((s) =>
    s.name === "Upload the verdict"
      ? [
          { name: WRITE_STEP, status: "completed", conclusion: "success" },
          { ...s, conclusion: "failure" },
        ]
      : [s],
  );
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const { code, reruns, outputs } = await reconcile({
      pulls: [],
      runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: [{ ...job, conclusion: "failure", steps }] }],
      env: { GITHUB_STEP_SUMMARY: summary },
    });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), ["", "", ""]);
    assert.match(readFileSync(summary, "utf8"), /lane run 201 \(\.github\/workflows\/pr-verify\.yml\) ended failure after its verdict write started/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a verify run is read across all three legs: a fallback write held, a fallback loss re-run", async () => {
  const handedOff = (name) => ({
    name,
    status: "completed",
    conclusion: "success",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: JUDGE_PREDECESSOR, status: "completed", conclusion: "success" },
      { name: JUDGE_STEP, status: "completed", conclusion: "success" },
      { name: WRITE_STEP, status: "completed", conclusion: "skipped" },
      { name: "Upload the verdict", status: "completed", conclusion: "skipped" },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
  });
  const fallback = (write, upload) => ({
    name: "Check Intent Fallback",
    status: "completed",
    conclusion: "failure",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: JUDGE_PREDECESSOR, status: "completed", conclusion: "success" },
      { name: JUDGE_STEP, status: "completed", conclusion: "success" },
      { name: WRITE_STEP, status: "completed", conclusion: write },
      { name: "Upload the verdict", status: "completed", conclusion: upload },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
  });
  const jobs = (last) => [handedOff("check-intent"), handedOff("check-intent-subscription"), last];
  const held = await reconcile({ pulls: [], runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: jobs(fallback("success", "failure")) }] });
  assert.equal(held.code, 0);
  assert.deepEqual(held.reruns, []);
  assert.deepEqual(records(held.outputs), ["", "", ""]);
  const lost = await reconcile({ pulls: [], runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: jobs(fallback("skipped", "skipped")) }] });
  assert.equal(lost.code, 0);
  assert.deepEqual(lost.reruns, [201]);
  assert.deepEqual(records(lost.outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
});

test("a verify run whose credit gate skipped the key is read on the subscription leg", async () => {
  const key = {
    name: "Check Intent",
    status: "completed",
    conclusion: "success",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: "Hand the reads on", status: "completed", conclusion: "success" },
      { name: "Read the key's credit history", status: "completed", conclusion: "success" },
      { name: JUDGE_PREDECESSOR, status: "completed", conclusion: "skipped" },
      { name: JUDGE_STEP, status: "completed", conclusion: "skipped" },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
  };
  const subscription = (write, upload) => ({
    name: "Check Intent Subscription",
    status: "completed",
    conclusion: "failure",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: JUDGE_PREDECESSOR, status: "completed", conclusion: "success" },
      { name: JUDGE_STEP, status: "completed", conclusion: "success" },
      { name: WRITE_STEP, status: "completed", conclusion: write },
      { name: "Upload the verdict", status: "completed", conclusion: upload },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
  });
  const held = await reconcile({ pulls: [], runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: [key, subscription("success", "failure")] }] });
  assert.deepEqual(held.reruns, []);
  const lost = await reconcile({ pulls: [], runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: [key, subscription("skipped", "skipped")] }] });
  assert.deepEqual(lost.reruns, [201]);
  assert.deepEqual(records(lost.outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
});

test("a verify run that failed on its first attempt is recorded and re-run once", async () => {
  const { code, reruns, outputs } = await reconcile({
    pulls: [],
    runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: verifyJob("failure") }],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
});

const heldJob = ({ marked = true, notes = [{ annotation_level: "notice", title: "pr-verify", message: "held: pr-verify could not resolve the pull request: GET /repos/x failed with status 502" }] } = {}) => [
  {
    id: 7001,
    name: "Check Intent",
    status: "completed",
    conclusion: "success",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: "Resolve the pull request", status: "completed", conclusion: "success" },
      { name: "Note the hold", status: "completed", conclusion: marked ? "success" : "skipped" },
      { name: "Check the trigger", status: "completed", conclusion: "skipped" },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
    notes,
  },
];
const heldRun = (id, opts = {}, job = {}) => ({ ...verifyRun(id, { conclusion: "success", created: "2026-10-19T19:40:00Z", ...opts }), jobs: heldJob(job) });

test("a verify run held green on a GitHub fault is recorded and re-run once on the next pass", async () => {
  const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [heldRun(301)] });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [301]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-301-2-${MAIN_TIP}`, "", ""]);
});

test("a succeeded verify run with no hold is not re-run, its annotations are not read, and it is settled", async () => {
  const { code, reruns, calls, settled } = await reconcile({ pulls: [], runs: [heldRun(302, {}, { marked: false })], carry: null });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
  assert.ok(calls.every((c) => !c.includes("/check-runs/")));
  assert.deepEqual(settled.runs, [{ id: 302, reason: "" }]);
});

test("a held verify run is not re-run without the resolver's held notice, at attempt 2, past the window, or while Actions is not operational", async () => {
  const cases = {
    "no notice": { runs: [heldRun(303, {}, { notes: [{ annotation_level: "notice", message: "api calls: 12" }] })] },
    "attempt 2": { runs: [heldRun(304, { attempt: 2 })] },
    "past the window": { runs: [heldRun(305, { created: "2026-10-19T13:30:00Z" })] },
    "Actions degraded": { runs: [heldRun(306)], status: statusWith("degraded_performance") },
  };
  for (const [label, options] of Object.entries(cases)) {
    const { code, reruns } = await reconcile({ pulls: [], ...options });
    assert.equal(code, 0, label);
    assert.deepEqual(reruns, [], label);
  }
});

test("after a 10-hour outage, a run held 9 hours ago is re-run, listed from the last pass that read", async () => {
  const lastRead = carryOf([]).replace(/}$/, `,"held_since":"2026-10-19T04:00:00.000Z"}`);
  const { code, reruns, calls, settled } = await reconcile({ pulls: [], runs: [heldRun(307, { created: "2026-10-19T11:00:00Z" })], carry: lastRead });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [307]);
  assert.ok(calls.some((c) => c.includes("/workflows/pr-verify.yml/runs?created=%3E%3D2026-10-19T04%3A00%3A00Z&status=success&")));
  assert.equal(settled.held_since, "2026-10-19T11:00:00.000Z");
});

test("a run created 10 hours ago, still going at one pass and held at the next, is re-run once", async () => {
  const going = { ...verifyRun(501, { status: "in_progress", created: "2026-10-19T10:00:00Z" }), jobs: [] };
  const first = await reconcile({ pulls: [], runs: [going], carry: null });
  assert.equal(first.code, 0);
  assert.deepEqual(first.reruns, []);
  assert.equal(first.settled.held_since, "2026-10-19T10:00:00.000Z");
  const held = heldRun(501, { created: "2026-10-19T10:00:00Z" });
  const second = await reconcile({ pulls: [], runs: [held], carry: JSON.stringify(first.settled) });
  assert.equal(second.code, 0);
  assert.deepEqual(second.reruns, [501]);
  const alone = await reconcile({ pulls: [], runs: [held], carry: null });
  assert.deepEqual(alone.reruns, []);
});

const heldReads = (calls, id) => calls.filter((c) => c.includes(`/actions/runs/${id}/attempts/1/jobs`) || c.includes("/check-runs/7001/annotations"));
test("a held run's hold is carried: the next pass reads none of its jobs or annotations and re-runs it the same way", async () => {
  const first = await reconcile({ pulls: [], runs: [heldRun(301)], carry: null });
  assert.equal(heldReads(first.calls, 301).length, 2,"the first pass reads the run's jobs and the held job's annotations");
  assert.deepEqual(first.reruns, [301]);
  const second = await reconcile({ pulls: [], runs: [heldRun(301)], carry: JSON.stringify(first.settled) });
  assert.equal(second.code, 0);
  assert.deepEqual(heldReads(second.calls, 301), [], "a carried hold is not read again");
  assert.deepEqual(second.reruns, first.reruns);
  assert.deepEqual(records(second.outputs), records(first.outputs));
  assert.deepEqual(second.settled.jobs, first.settled.jobs, "the hold is carried on to the pass after");
});

test("a held run whose updated_at changed is read again rather than taken from the carry", async () => {
  const first = await reconcile({ pulls: [], runs: [heldRun(301)], carry: null });
  const changed = await reconcile({ pulls: [], runs: [heldRun(301, { updated: "2026-10-19T19:50:00Z" })], carry: JSON.stringify(first.settled) });
  assert.equal(changed.code, 0);
  assert.equal(heldReads(changed.calls, 301).length, 2);
  assert.deepEqual(changed.reruns, [301]);
});

test("a pass reads at most 100 succeeded runs' jobs for a hold, oldest first, and the next pass starts at the first it left", async () => {
  const runs = Array.from({ length: 120 }, (_, i) =>
    heldRun(400 + i, { created: new Date(Date.parse("2026-10-19T05:00:00Z") + i * 60_000).toISOString().replace(/\.\d{3}Z$/, "Z") }, { marked: false }),
  );
  const lastRead = carryOf([]).replace(/}$/, `,"held_since":"2026-10-19T04:00:00.000Z"}`);
  const { code, calls, settled } = await reconcile({ pulls: [], runs, carry: lastRead });
  assert.equal(code, 0);
  assert.equal(calls.filter((c) => /\/actions\/runs\/4[0-9]{2}\/attempts\/1\/jobs/.test(c)).length, 100);
  assert.equal(settled.runs.length, 100);
  assert.equal(settled.held_since, "2026-10-19T06:40:00.000Z");
});

test("a succeeded run that follows no open head's newest checks is not read for a hold, while a held one that does is re-run", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code, reruns, calls, settled } = await reconcile({
    pulls: [pr(1)],
    runs: [
      doneChecks(101, 1, "2026-10-19T19:00:00Z"),
      heldRun(310, { created: "2026-10-19T16:00:00Z" }, { marked: false }),
      heldRun(311, { created: "2026-10-19T17:30:00Z" }),
      heldRun(312, { created: "2026-10-19T19:00:04Z" }),
      heldRun(313, { created: "2026-10-19T19:10:00Z" }, { marked: false }),
    ],
    carry: null,
  });
  assert.equal(code, 0);
  assert.deepEqual(jobReads(calls), [312, 313], "only the runs head 1's 19:00 checks completion owns are read");
  assert.deepEqual(reruns, [312]);
  assert.deepEqual(settled.runs, [{ id: 313, reason: "" }], "a run left unread is not settled, so a pass that cannot rule it out reads it");
  assert.equal(settled.held_since, "2026-10-19T14:00:00.000Z", "a run left unread holds no later pass's listing back");
  assert.ok(
    log.mock.calls.some((c) => /2 succeeded runs follow no open pull request's newest checks run/.test(c.arguments[0])),
    "the pass names how many runs it left unread",
  );
});

test("a succeeded run is read for a hold when an open head's run listing failed or no open head's checks start its lane", async () => {
  const runs = [doneChecks(101, 1, "2026-10-19T19:00:00Z"), heldRun(320, { created: "2026-10-19T16:00:00Z" })];
  const failedHead = await reconcile({ pulls: [pr(1), pr(2)], runs, fail: { [`GET /repos/${REPO}/actions/runs?head_sha=${sha(2)}&per_page=100`]: new Error("HTTP 502") } });
  assert.deepEqual(jobReads(failedHead.calls), [320], "with a head unread, the run may be that head's");
  assert.deepEqual(failedHead.reruns, [320]);
  const review = { ...mainReviewRun(321, { conclusion: "success", created: "2026-10-19T16:00:00Z" }), jobs: [] };
  const failedChecks = run(102, sha(1), { conclusion: "failure", created: "2026-10-19T18:50:00Z", updated: "2026-10-19T19:00:00Z", jobs: [] });
  const noStart = await reconcile({ pulls: [pr(1)], runs: [failedChecks, review] });
  assert.ok(jobReads(noStart.calls).includes(321), "no open head could own the review run, so nothing rules it out");
});

const switchStopped = (name = "Check Intent") => [
  {
    name,
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: "Check the kill switch", status: "completed", conclusion: "success" },
      { name: "Report the kill switch", status: "completed", conclusion: "failure" },
      { name: "Check the trigger", status: "completed", conclusion: "skipped" },
    ],
  },
];

test("a verify run the kill switch stopped is re-run once the switch is off", async () => {
  const { reruns } = await reconcile({ pulls: [], runs: [{ ...verifyRun(201, { conclusion: "failure" }), jobs: switchStopped() }] });
  assert.deepEqual(reruns, [201]);
});

const checksAt = (id, n, done) => run(id, sha(n), { conclusion: "success", created: done.replace("T12:00:00Z", "T11:50:00Z"), updated: done });
const oldVerify = (id, created, jobs) => ({ ...verifyRun(id, { conclusion: "failure", created }), jobs });

test("a verify run the kill switch stopped past the lookback is re-run within the re-run window when it pairs with an open head's newest checks", async () => {
  const { code, reruns, outputs, calls } = await reconcile({
    pulls: [pr(1), pr(2), pr(3)],
    runs: [
      checksAt(101, 1, "2026-10-10T12:00:00Z"),
      oldVerify(201, "2026-10-10T12:00:30Z", switchStopped("Check Intent Fallback")),
      oldVerify(205, "2026-10-10T12:30:00Z", switchStopped()),
      checksAt(102, 2, "2026-10-12T12:00:00Z"),
      oldVerify(202, "2026-10-12T12:00:30Z", verifyJob("failure")),
      oldVerify(203, "2026-10-05T00:00:00Z", switchStopped()),
      checksAt(103, 3, "2026-09-19T12:00:00Z"),
      oldVerify(204, "2026-09-19T12:00:30Z", switchStopped()),
    ],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201], "202 failed on its judge step, 203 follows no open head, 204 is past the 30-day window, 205 started 30 minutes after head 1's checks");
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
  assert.deepEqual(jobReads(calls), [201, 202], "only the one run paired to each open head's newest checks is read");
  assert.ok(calls.some((c) => c.includes("/workflows/pr-verify.yml/runs?created=2026-09-19T20%3A00%3A00Z..2026-10-18T20%3A00%3A00Z&status=failure&")));
  assert.ok(calls.some((c) => c.includes("/workflows/pr-verify.yml/runs?created=%3E%3D2026-10-18T20%3A00%3A00Z&status=failure&")), "the lookback's failures are listed as before");
});

test("the older verify listing starts from the time a head's checks started pr-verify, not from a later checks run on that head", async () => {
  const later = run(111, sha(1), { conclusion: "cancelled", created: "2026-10-11T11:50:00Z", updated: "2026-10-11T12:00:00Z" });
  const { code, reruns, calls } = await reconcile({
    pulls: [pr(1)],
    runs: [checksAt(101, 1, "2026-10-10T12:00:00Z"), later, oldVerify(201, "2026-10-10T12:00:30Z", switchStopped())],
  });
  assert.equal(code, 0);
  assert.ok(reruns.includes(201), "the stopped verify run head 1's checks started is listed and re-run");
  assert.ok(calls.some((c) => c.includes("/workflows/pr-verify.yml/runs?created=2026-10-10T11%3A59%3A00Z..2026-10-18T20%3A00%3A00Z&status=failure&")), "the listing starts a minute before the start, not before the cancelled run");
});

test("a verify listing of older failures past its page cap drops only the older runs", async () => {
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const older = Array.from({ length: LANE_RUN_PAGES * 100 + 1 }, (_, i) => oldVerify(10_000 + i, new Date(Date.parse("2026-10-10T12:00:00Z") + i * 60_000).toISOString().replace(".000Z", "Z"), switchStopped()));
    const { code, reruns, calls } = await reconcile({
      pulls: [pr(1), pr(2)],
      runs: [
        checksAt(101, 1, "2026-10-10T12:00:00Z"),
        ...older,
        run(102, sha(2), { conclusion: "success", created: "2026-10-19T18:50:00Z", updated: "2026-10-19T18:59:00Z" }),
        { ...verifyRun(201, { conclusion: "failure" }), jobs: switchStopped() },
      ],
      env: { GITHUB_STEP_SUMMARY: summary },
    });
    assert.equal(code, 0);
    assert.deepEqual(reruns, [201]);
    assert.deepEqual(jobReads(calls), [201]);
    assert.match(readFileSync(summary, "utf8"), /pr-verify\.yml: its failed runs created 2026-10-10T11:59:00Z\.\.2026-10-18T20:00:00Z were not listed \(.*has more than 5 pages\); only kill switch stops from the last 24 hours are re-run/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a failed verify run's second attempt is never re-run", async () => {
  const { reruns, outputs } = await reconcile({
    pulls: [],
    runs: [{ ...verifyRun(201, { conclusion: "failure", attempt: 2 }), jobs: verifyJob("failure") }],
  });
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

test("pr-verify fails a run the kill switch stopped in every leg, so the reconciler sees it", () => {
  const legs = judgingLegs();
  for (const { name, body } of legs) {
    const reports = legSteps(body).filter((s) => s.startsWith("      - name: Report the kill switch\n"));
    assert.equal(reports.length, 1, name);
    assert.match(reports[0], /\n[ ]+if: steps\.kill\.outputs\.proceed != 'true'\n/, name);
    assert.match(reports[0], /::error::/, name);
    assert.match(reports[0], /\n[ ]+exit 1\n/, name);
  }
});

test("a verify run lost after it started but before its judge step is re-run", async () => {
  const { reruns } = await reconcile({
    pulls: [],
    runs: [
      { ...verifyRun(201), jobs: verifyJob(null) },
      { ...verifyRun(202), jobs: verifyJob("skipped"), created_at: "2026-10-19T19:00:00Z" },
    ],
  });
  assert.deepEqual(reruns, [201, 202]);
});

test("a verify run none of whose first-attempt jobs started is never re-run or recorded", async () => {
  for (const jobs of [[], [{ name: "verify", status: "completed", conclusion: "cancelled", steps: [] }]]) {
    const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs }] });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), ["", "", ""]);
  }
});

// A listed job's `steps` is optional (https://docs.github.com/en/rest/actions/workflow-jobs#list-jobs-for-a-workflow-run),
// and a job cut short before its judge step lists none either; neither shows the judge step started.
test("a verify run with a final job listing and unknown steps is held and carried", async () => {
  const cut = [{ name: "Check the trigger", status: "completed", conclusion: "cancelled" }];
  const midCut = [
    { number: 1, name: "Set up job", status: "completed", conclusion: "success" },
    { number: 2, name: "Check the trigger", status: "completed", conclusion: "success" },
    { number: 4, name: "Upload the verdict", status: "pending", conclusion: null },
  ];
  const tailCut = [
    { number: 1, name: "Set up job", status: "completed", conclusion: "success" },
    { number: 2, name: "Check the trigger", status: "completed", conclusion: "success" },
  ];
  const stale = [
    { number: 1, name: "Set up job", status: "completed", conclusion: "success" },
    { number: 2, name: "Check the trigger", status: "completed", conclusion: "success" },
    { number: 3, name: "Judge the pull request", status: "in_progress", conclusion: null },
    { number: 4, name: "Upload the verdict", status: "pending", conclusion: null },
    { number: 9, name: "Complete job", status: "completed", conclusion: "success" },
  ];
  for (const [label, steps] of Object.entries({ empty: [], cut, midCut, tailCut, stale })) {
    const { code, reruns, outputs, settled } = await reconcile({
      pulls: [],
      carry: null,
      runs: [{ ...verifyRun(201), jobs: [{ name: "verify", status: "completed", conclusion: "cancelled", runner_id: 7, steps }] }],
    });
    assert.equal(code, 0, label);
    assert.deepEqual(settled.runs, [{ id: 201, reason: TRUNCATED_STEPS }], label);
    assert.deepEqual(reruns, [], label);
    assert.deepEqual(records(outputs), ["", "", ""], label);
  }
});

test("a verify run whose job lost its runner is re-run when its cut list stops before the judge step, from the job's annotations", async () => {
  const lostAt = (running) => ({
    id: 88,
    name: "verify",
    status: "completed",
    conclusion: "failure",
    runner_id: 7,
    steps: [
      { number: 1, name: "Set up job", status: "completed", conclusion: "success" },
      { number: 2, name: "Check the trigger", status: "completed", conclusion: "success" },
      { number: 3, name: running, status: "in_progress", conclusion: null },
    ],
    notes: [{ annotation_level: "failure", message: "The hosted runner: GitHub Actions 7 lost communication with the server." }],
  });
  const before = await reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs: [lostAt("Read the spec")] }] });
  assert.equal(before.code, 0);
  assert.deepEqual(before.reruns, [201]);
  assert.deepEqual(records(before.outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
  assert.ok(before.calls.includes(`GET /repos/${REPO}/check-runs/88/annotations?per_page=100`));
  const during = await reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs: [lostAt(JUDGE_STEP)] }] });
  assert.equal(during.code, 0);
  assert.deepEqual(during.reruns, []);
  assert.deepEqual(records(during.outputs), ["", "", ""]);
  const unnoted = await reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs: [{ ...lostAt("Read the spec"), notes: [] }] }] });
  assert.equal(unnoted.code, 0);
  assert.deepEqual(unnoted.reruns, []);
  assert.deepEqual(records(unnoted.outputs), ["", "", ""]);
});

test("a runner-loss annotation counts only on a failed job whose cut list stops before the judge step's predecessor", async () => {
  const cutAt = (names, conclusion = "failure") => ({
    id: 88,
    name: "verify",
    status: "completed",
    conclusion,
    runner_id: 7,
    steps: names.map((name, i) => ({ number: i + 1, name, status: i === names.length - 1 ? "in_progress" : "completed", conclusion: i === names.length - 1 ? null : "success" })),
    notes: [{ annotation_level: "failure", message: "The hosted runner lost communication with the server." }],
  });
  const early = ["Set up job", "Check the trigger", "Read the spec"];
  const run201 = (job) => reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs: [job] }] });
  const genuine = await run201(cutAt(early));
  assert.equal(genuine.code, 0);
  assert.deepEqual(genuine.reruns, [201]);
  for (const reached of [JUDGE_PREDECESSOR, JUDGE_STEP]) {
    const echoed = await run201(cutAt([...early, reached]));
    assert.equal(echoed.code, 0, reached);
    assert.deepEqual(echoed.reruns, [], reached);
    assert.deepEqual(records(echoed.outputs), ["", "", ""], reached);
  }
  const notFailed = await run201(cutAt(early, "cancelled"));
  assert.equal(notFailed.code, 0);
  assert.deepEqual(notFailed.reruns, []);
  assert.deepEqual(records(notFailed.outputs), ["", "", ""]);
  const judgeNotFailed = await run201(cutAt([...early, JUDGE_STEP], "cancelled"));
  assert.equal(judgeNotFailed.code, 0);
  assert.deepEqual(judgeNotFailed.reruns, []);
});

test("a verify run whose judge step is listed with no conclusion is re-run once", async () => {
  const [job] = verifyJob(null);
  const steps = job.steps.map((s) => (s.name === "Judge the pull request" ? { ...s, status: "completed", conclusion: null } : s));
  const { reruns, outputs } = await reconcile({ pulls: [], runs: [{ ...verifyRun(201), jobs: [{ ...job, steps }] }] });
  assert.deepEqual(reruns, [201]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
});

test("a verify run whose jobs cannot be read is not re-run", async () => {
  const { code, reruns, outputs } = await reconcile({
    pulls: [],
    runs: [verifyRun(201)],
    fail: { [`GET /repos/${REPO}/actions/runs/201/attempts/1/jobs?per_page=100`]: new GitHubError(500, "boom") },
  });
  assert.equal(code, 1);
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

const MAIN_REVIEW_JOBS = fixture("jobs-40892239796.json").jobs;
const mainReviewRun = (id, opts = {}, jobs = MAIN_REVIEW_JOBS) => ({
  ...run(id, MAIN_TIP, { path: MAIN_REVIEW, event: "workflow_run", conclusion: "failure", ...opts }),
  head_branch: "main",
  jobs,
});

test("a main-run review that ended failure with no verdict is recorded and re-run once", async () => {
  const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [mainReviewRun(301)] });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [301]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-301-2-${MAIN_TIP}`, "", ""]);
});

test("a main-run review at attempt 2, or none of whose jobs started, is never re-run or recorded", async () => {
  const notStarted = MAIN_REVIEW_JOBS.map((job) => ({ ...job, conclusion: "cancelled", steps: [] }));
  for (const lost of [mainReviewRun(301, { attempt: 2 }), mainReviewRun(301, { conclusion: "cancelled" }, notStarted)]) {
    const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [lost] });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), ["", "", ""]);
  }
});

test("a main-run review whose verdict write started in any lane is held with its reason", async () => {
  const [first, ...rest] = MAIN_REVIEW_JOBS;
  const wrote = { ...first, steps: first.steps.map((s) => (s.name === WRITE_STEP ? { ...s, conclusion: "success" } : s)) };
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [mainReviewRun(301, {}, [wrote, ...rest])], env: { GITHUB_STEP_SUMMARY: summary } });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), ["", "", ""]);
    assert.match(readFileSync(summary, "utf8"), /lane run 301 \(\.github\/workflows\/pr-review-main\.yml\) ended failure after its verdict write started/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const withNotes = (run) =>
  fixture(`jobs-${run}.json`).jobs.map((job) => (job.conclusion === "failure" ? { ...job, notes: fixture(`annotations-${job.id}.json`) } : job));
const SETUP_FAILED_RUN = withNotes(45535944989);
const SETUP_FAILED_WRITTEN_RUN = withNotes(45533783420);

test("a main-run review whose only job that ran failed at job setup is re-run once, with no listing failure", async () => {
  const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [mainReviewRun(301, {}, SETUP_FAILED_RUN)] });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [301]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-301-2-${MAIN_TIP}`, "", ""]);
});

test("a main-run review with a job failed at job setup is still held when another lane's verdict write started", async () => {
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [mainReviewRun(301, {}, SETUP_FAILED_WRITTEN_RUN)], env: { GITHUB_STEP_SUMMARY: summary } });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), ["", "", ""]);
    assert.match(readFileSync(summary, "utf8"), /lane run 301 \(\.github\/workflows\/pr-review-main\.yml\) ended failure after its verdict write started/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const truncatedReviewJobs = () => SETUP_FAILED_RUN.map((job) =>
  job.conclusion === "failure"
    ? {
        ...job,
        steps: [
          { number: 1, name: "Set up job", status: "completed", conclusion: "success" },
          { number: 2, name: "Resolve main's tip", status: "completed", conclusion: "failure" },
        ],
        notes: [],
      }
    : job,
);

test("a main-run review with a failed job cut after setup is held and carried", async () => {
  const runs = [mainReviewRun(301, {}, truncatedReviewJobs())];
  const { code, reruns, outputs, settled } = await reconcile({ pulls: [], runs, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(settled.runs, [{ id: 301, reason: TRUNCATED_STEPS }]);
  const next = await reconcile({ pulls: [], runs, carry: JSON.stringify(settled) });
  assert.equal(next.code, 0);
  assert.deepEqual(jobReads(next.calls), []);
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

test("a fresh main-run review with truncated steps is read again, not carried", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const fresh = new Date(NOW - 60_000).toISOString().replace(".000Z", "Z");
  const run = mainReviewRun(301, { created: fresh, updated: fresh }, truncatedReviewJobs());
  const { code, reruns, settled } = await reconcile({ pulls: [], runs: [run], carry: null });
  assert.equal(code, 1);
  assert.deepEqual(reruns, []);
  assert.deepEqual(settled.runs, []);
  assert.match(log.mock.calls.map((call) => call.arguments[0]).join("\n"), /a job's steps did not list in full, so which steps ran is unknown/);
});

test("a main-run review with truncated steps and a short job listing fails the pass", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const jobs = truncatedReviewJobs();
  const run = { ...mainReviewRun(301, {}, jobs), jobsTotal: jobs.length + 1 };
  const { code, reruns, settled } = await reconcile({ pulls: [], runs: [run], carry: null });
  assert.equal(code, 1);
  assert.deepEqual(reruns, []);
  assert.deepEqual(settled.runs, []);
  assert.match(log.mock.calls.map((call) => call.arguments[0]).join("\n"), /a job's steps did not list in full, so which steps ran is unknown/);
});

const MAIN_HELD_NOTE = /echo "::notice title=pr-review-main::(held: [^"]*)"/
  .exec(readFileSync(new URL("../../workflows/pr-review-main.yml", import.meta.url), "utf8"))[1]
  .replace("$retry_call_unknown", "failed 3 times");
const mainHeldJobs = ({ holder = "Trigger", marked = true, notes = [{ annotation_level: "notice", title: "pr-review-main", message: MAIN_HELD_NOTE }], wrote = false } = {}) => [
  ...(wrote
    ? [
        {
          id: 8000,
          name: "Review (claude-security-review)",
          status: "completed",
          conclusion: "success",
          steps: [
            { name: "Set up job", status: "completed", conclusion: "success" },
            { name: REVIEW_STEP, status: "completed", conclusion: "success" },
            { name: WRITE_STEP, status: "completed", conclusion: "success" },
            { name: "Complete job", status: "completed", conclusion: "success" },
          ],
        },
      ]
    : []),
  {
    id: 8001,
    name: holder,
    status: "completed",
    conclusion: "success",
    steps: [
      { name: "Set up job", status: "completed", conclusion: "success" },
      { name: "Check the trigger", status: "completed", conclusion: "success" },
      { name: "Select a lane-source pull request", status: "completed", conclusion: "success" },
      { name: "Note the hold", status: "completed", conclusion: marked ? "success" : "skipped" },
      { name: "Complete job", status: "completed", conclusion: "success" },
    ],
    notes,
  },
];
const mainHeldRun = (id, job = {}, opts = {}) => mainReviewRun(id, { conclusion: "success", created: "2026-10-19T19:40:00Z", ...opts }, mainHeldJobs(job));

test("a main-run review held green on an unread file list is recorded and re-run once", async () => {
  const { code, reruns, outputs } = await reconcile({ pulls: [], runs: [mainHeldRun(311)] });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [311]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-311-2-${MAIN_TIP}`, "", ""]);
  assert.deepEqual((await reconcile({ pulls: [], runs: [mainHeldRun(311, { holder: "Review Subscription (claude-review)" })] })).reruns, [311]);
});

test("a succeeded main-run review with no hold, or with no held notice, is not re-run, and one with no marker is settled", async () => {
  const unmarked = await reconcile({ pulls: [], runs: [mainHeldRun(312, { marked: false })], carry: null });
  assert.equal(unmarked.code, 0);
  assert.deepEqual(unmarked.reruns, []);
  assert.ok(unmarked.calls.every((c) => !c.includes("/check-runs/")));
  assert.deepEqual(unmarked.settled.runs, [{ id: 312, reason: "" }]);
  const unnoted = await reconcile({ pulls: [], runs: [mainHeldRun(313, { notes: [{ annotation_level: "notice", message: "lane source changed: true" }] })] });
  assert.deepEqual(unnoted.reruns, []);
  assert.deepEqual((await reconcile({ pulls: [], runs: [mainHeldRun(314, {}, { attempt: 2 })] })).reruns, []);
});

test("a held main-run review where a verdict write started in another job is held for good with its reason", async () => {
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const { code, reruns, outputs, settled } = await reconcile({ pulls: [], runs: [mainHeldRun(315, { holder: "Review Subscription (claude-review)", wrote: true })], carry: null, env: { GITHUB_STEP_SUMMARY: summary } });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), ["", "", ""]);
    assert.deepEqual(settled.runs, [{ id: 315, reason: "after its verdict write started, so a re-run would judge the head again" }]);
    assert.match(readFileSync(summary, "utf8"), /lane run 315 \(\.github\/workflows\/pr-review-main\.yml\) ended success after its verdict write started/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a held main-run review waits out the upstream gate and is listed again next pass, while a held pr-verify run is re-run", async () => {
  const upstream = { ...UPSTREAM_OK, [NPM_COMPONENTS]: NPM_OUTAGE };
  const runs = [mainHeldRun(316)];
  const { code, reruns, outputs, settled } = await reconcile({ pulls: [], runs, upstream, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
  assert.deepEqual(settled.runs, []);
  assert.deepEqual((await reconcile({ pulls: [], runs, carry: JSON.stringify(settled) })).reruns, [316]);
  assert.deepEqual((await reconcile({ pulls: [], runs: [heldRun(317)], upstream })).reruns, [317]);
});

test("a main-run review re-run shares the cap of 3 with pr-verify re-runs, oldest first", async () => {
  const { reruns, outputs } = await reconcile({
    pulls: [],
    runs: [
      verifyRun(201, { created: "2026-10-19T19:00:00Z" }),
      mainReviewRun(301, { created: "2026-10-19T18:00:00Z" }),
      verifyRun(202, { created: "2026-10-19T19:10:00Z" }),
      mainReviewRun(302, { created: "2026-10-19T19:20:00Z" }),
    ],
  });
  assert.deepEqual(reruns, [301, 201, 202]);
  assert.deepEqual(records(outputs), [301, 201, 202].map((id) => `reconcile-rerun-${id}-2-${MAIN_TIP}`));
});

const doneChecks = (id, n, done) => run(id, sha(n), { conclusion: "success", created: "2026-10-19T16:50:00Z", updated: done });
const deferredLanes = (log) => log.mock.calls.map((c) => c.arguments[0]).filter((line) => / deferred, /.test(line)).map((line) => Number(/lane run ([0-9]+) /.exec(line)?.[1]));

const supersededLanes = (log) => log.mock.calls.map((c) => c.arguments[0]).filter((line) => /judges no open head/.test(line)).map((line) => Number(/lane run ([0-9]+) /.exec(line)?.[1]));

test("lane runs of open heads go first, oldest first, ahead of newer runs, and a run older than every open head's checks is not re-run", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code, reruns } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [
      doneChecks(101, 1, "2026-10-19T17:00:00Z"),
      doneChecks(102, 2, "2026-10-19T17:30:00Z"),
      verifyRun(210, { created: "2026-10-19T16:00:00Z" }),
      verifyRun(211, { created: "2026-10-19T17:00:04Z" }),
      verifyRun(212, { created: "2026-10-19T17:30:04Z" }),
      verifyRun(221, { created: "2026-10-19T19:00:00Z" }),
      verifyRun(222, { created: "2026-10-19T19:10:00Z" }),
      verifyRun(223, { created: "2026-10-19T19:20:00Z" }),
    ],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [211, 212, 221], "the two matched runs, then the oldest unmatched one");
  assert.deepEqual(deferredLanes(log), [222, 223], "every live lane run not re-run is named as deferred");
  assert.deepEqual(supersededLanes(log), [210], "the run created an hour before the oldest open head's checks completed is named, not deferred");
});

test("a second lane run for one head goes behind every matched run, while each lane matches the head once", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code, reruns } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [
      doneChecks(101, 1, "2026-10-19T17:00:00Z"),
      doneChecks(102, 2, "2026-10-19T17:30:00Z"),
      verifyRun(231, { created: "2026-10-19T17:00:04Z" }),
      verifyRun(232, { created: "2026-10-19T17:00:30Z" }),
      mainReviewRun(331, { created: "2026-10-19T17:00:05Z" }),
      verifyRun(233, { created: "2026-10-19T17:30:04Z" }),
    ],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [231, 331, 233], "head 1's closest verify and review runs, then head 2's verify run");
  assert.deepEqual(deferredLanes(log), [232], "the duplicate waits and is named");
});

test("a lane run created more than 60 s before or 15 minutes after a head's checks completion is not matched", async () => {
  const { code, reruns } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [
      doneChecks(101, 1, "2026-10-19T17:00:00Z"),
      doneChecks(102, 2, "2026-10-19T15:00:00Z"),
      verifyRun(240, { created: "2026-10-19T16:00:00Z" }),
      verifyRun(241, { created: "2026-10-19T16:58:59Z" }),
      verifyRun(242, { created: "2026-10-19T17:15:01Z" }),
      verifyRun(244, { created: "2026-10-19T17:14:59Z" }),
    ],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [244, 240, 241], "head 2's checks done at 15:00 match no run, and keep every run created after them");
});

test("a held verify run on an open head's current checks is re-run within two passes, ahead of older failed lane runs", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const at = (minutes) => new Date(Date.parse("2026-10-19T17:00:00Z") + minutes * 60_000).toISOString().replace(/\.\d{3}Z$/, "Z");
  const plus4s = (minutes) => new Date(Date.parse(at(minutes)) + 4000).toISOString().replace(/\.\d{3}Z$/, "Z");
  const pulls = [1, 2, 3, 4, 5, 6, 7].map((n) => pr(n));
  const checks = [5, 6, 7, 1, 2, 3, 4].map((n, i) => doneChecks(100 + n, n, at(i * 10)));
  const failedLanes = [5, 6, 7].map((n, i) => ({ ...verifyRun(250 + n, { conclusion: "failure", created: plus4s(i * 10) }), jobs: verifyJob("failure") }));
  const held = (n, opts = {}) => heldRun(350 + n, { created: plus4s((n + 2) * 10), ...opts });
  const first = await reconcile({ pulls, runs: [...checks, ...failedLanes, ...[1, 2, 3, 4].map((n) => held(n))] });
  assert.equal(first.code, 0);
  assert.deepEqual(first.reruns, [351, 352, 353], "heads 1-4 are all held on one rate limit; the held runs take the three places, oldest first, ahead of heads 5-7's older failed runs");
  assert.deepEqual(deferredLanes(log), [354, 255, 256, 257]);
  const finishedAtAttempt2 = [1, 2, 3].map((n) => held(n, { attempt: 2 }));
  const second = await reconcile({ pulls, runs: [...checks, ...failedLanes, ...finishedAtAttempt2, held(4)] });
  assert.equal(second.code, 0);
  assert.deepEqual(second.reruns, [354, 255, 256], "head 4's held run, the newest, is re-run on the second pass, then the failed runs");
});

const rateHeldVerify = (id, reset) =>
  heldRun(id, {}, {
    notes: [
      { annotation_level: "notice", title: "pr-verify", message: "held: pr-verify's trigger gate met a GitHub fault (read-fault); nothing is judged" },
      { annotation_level: "notice", message: `'gh api repos/${REPO}/pulls/1' was not sent: GitHub's core API rate limit holds until ${reset}` },
    ],
  });

test("a verify run held on a rate limit is not re-run until a minute past the reset its job names, and the reset is carried", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const first = await reconcile({ pulls: [], runs: [rateHeldVerify(361, "2026-10-19T19:59:30Z")], carry: null });
  assert.equal(first.code, 0);
  assert.deepEqual(first.reruns, []);
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: lane run 361 (.github/workflows/pr-verify.yml) held on a GitHub rate limit; waiting for the rate-limit reset at 2026-10-19T19:59:30.000Z"));
  assert.equal(first.settled.jobs[0].reset, Date.parse("2026-10-19T19:59:30Z"), "the reset is carried with the hold");
  const carried = await reconcile({ pulls: [], runs: [rateHeldVerify(361, "2026-10-19T19:59:30Z")], carry: JSON.stringify(first.settled) });
  assert.deepEqual(heldReads(carried.calls, 361), [], "the carried hold is not read again");
  assert.deepEqual(carried.reruns, [], "the carried reset still holds the re-run");
  const exact = await reconcile({ pulls: [], runs: [rateHeldVerify(364, "2026-10-19T19:59:00Z")] });
  assert.deepEqual(exact.reruns, [], "at the reset plus the grace exactly (19:59:00Z plus RATE_RESET_GRACE_MS is NOW, 20:00:00Z), it still waits");
});

test("a verify run held on a rate limit is re-run, its own run id at attempt 2, once a minute past the reset has passed", async () => {
  const live = await reconcile({ pulls: [], runs: [rateHeldVerify(362, "2026-10-19T19:58:59Z")] });
  assert.equal(live.code, 0);
  assert.deepEqual(live.reruns, [362]);
  assert.deepEqual(records(live.outputs), [`reconcile-rerun-362-2-${MAIN_TIP}`, "", ""]);
  const first = await reconcile({ pulls: [], runs: [rateHeldVerify(363, "2026-10-19T19:59:30Z")], carry: null });
  const passed = { ...first.settled, jobs: first.settled.jobs.map((e) => ({ ...e, reset: Date.parse("2026-10-19T19:58:00Z") })) };
  const later = await reconcile({ pulls: [], runs: [rateHeldVerify(363, "2026-10-19T19:59:30Z")], carry: JSON.stringify(passed) });
  assert.equal(later.code, 0);
  assert.deepEqual(heldReads(later.calls, 363), [], "a carried reset that has passed needs no read of its jobs");
  assert.deepEqual(later.reruns, [363], "the carried reset that has passed lets the re-run go, though its annotations name a later one");
  assert.deepEqual(records(later.outputs), [`reconcile-rerun-363-2-${MAIN_TIP}`, "", ""]);
});

test("a lost lane run created before every open head's checks completed is not re-run, while the head's newest run is, and the pass writes clean", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code, reruns, outputs, calls } = await reconcile({
    pulls: [pr(1)],
    runs: [
      doneChecks(101, 1, "2026-10-19T19:00:00Z"),
      verifyRun(250, { created: "2026-10-19T17:00:04Z" }),
      verifyRun(251, { created: "2026-10-19T16:30:00Z" }),
      verifyRun(252, { created: "2026-10-19T19:00:04Z" }),
      heldRun(253, { created: "2026-10-19T16:00:00Z" }),
    ],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [252], "the head's newest run; the held run 253 follows no open head either");
  assert.ok(!jobReads(calls).includes(253), "a held run no open head owns is not read");
  assert.deepEqual(supersededLanes(log).sort(), [250, 251], "250 followed head 1's checks before they completed again at 19:00, and 251 follows no open head");
  assert.deepEqual(deferredLanes(log), []);
  assert.equal(outputs.clean, "true", "a left-out run defers nothing");
});

test("a lost lane run created from 60 s before to 2 hours after an open head's checks completed is re-run, outside the 15-minute match window too", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { reruns } = await reconcile({
    pulls: [pr(1)],
    runs: [
      doneChecks(101, 1, "2026-10-19T17:00:00Z"),
      verifyRun(260, { created: "2026-10-19T17:40:00Z" }),
      verifyRun(261, { created: "2026-10-19T16:59:30Z" }),
      verifyRun(262, { created: "2026-10-19T18:59:00Z" }),
      verifyRun(263, { created: "2026-10-19T16:58:59Z" }),
      verifyRun(264, { created: "2026-10-19T19:00:01Z" }),
    ],
  });
  assert.deepEqual(reruns, [261, 260, 262], "30 s before, 40 minutes after and 1 minute short of 2 hours after are kept");
  assert.deepEqual(supersededLanes(log).sort(), [263, 264], "61 s before and 2 hours 1 s after are left out");
});

test("an open head untouched for hours keeps only the lost runs near its own checks, not every later stale run", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { reruns } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [
      doneChecks(101, 1, "2026-10-19T08:00:00Z"),
      doneChecks(102, 2, "2026-10-19T19:00:00Z"),
      verifyRun(265, { created: "2026-10-19T09:00:00Z" }),
      verifyRun(266, { created: "2026-10-19T15:00:00Z" }),
    ],
  });
  assert.deepEqual(reruns, [265], "an hour after head 1's checks, so possibly head 1's");
  assert.deepEqual(supersededLanes(log), [266], "seven hours after head 1's checks and four before head 2's");
});

test("no lost lane run is left out when an open head's runs could not be listed", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { reruns } = await reconcile({
    pulls: [pr(1), pr(2)],
    runs: [doneChecks(101, 1, "2026-10-19T17:00:00Z"), verifyRun(270, { created: "2026-10-19T16:00:00Z" })],
    fail: { [`GET /repos/${REPO}/actions/runs?head_sha=${sha(2)}&per_page=100`]: new GitHubError(500, "boom") },
  });
  assert.deepEqual(reruns, [270], "head 2's checks may have completed before 16:00");
  assert.deepEqual(supersededLanes(log), []);
});

test("a newer failed checks run leaves out a lost verify run, which it starts again, but keeps a lost main-run review, which only a passed one starts", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { reruns, outputs } = await reconcile({
    pulls: [pr(1)],
    runs: [
      run(101, sha(1), { conclusion: "success", created: "2026-10-19T16:50:00Z", updated: "2026-10-19T17:00:00Z" }),
      failed(102, sha(1), { jobs: MIXED_JOBS, updated: "2026-10-19T19:00:00Z" }),
      mainReviewRun(330, { created: "2026-10-19T17:00:04Z" }),
      verifyRun(331, { created: "2026-10-19T17:00:30Z" }),
    ],
  });
  assert.deepEqual(reruns, [330], "pr-review-main runs only on a passed checks run, so nothing replaces the 17:00:04 review");
  assert.deepEqual(supersededLanes(log), [331], "pr-verify runs on a failed checks run too, so the 19:00 run started a newer one");
  assert.deepEqual(deferredLanes(log), []);
  assert.equal(outputs.clean, "true", "the review takes a place this pass, so no recovery work waits");
});

test("pr-verify and pr-review-main still start on the checks conclusions LANE_TRIGGERS names", () => {
  for (const [lanePath, conclusions] of LANE_TRIGGERS) {
    const text = readFileSync(new URL(`../../../${lanePath}`, import.meta.url), "utf8");
    const concurrency = /^concurrency:\n(?: .*\n)+/m.exec(text)?.[0] ?? "";
    assert.match(concurrency, /github\.event\.workflow_run\.conclusion == 'cancelled'/, `${lanePath} routes a cancelled upstream's run out of the head's group`);
    const workflow = text.replace(concurrency, "");
    const tests = [...workflow.matchAll(/github\.event\.workflow_run\.conclusion == '([a-z_]+)'/g)].map((m) => m[1]);
    assert.ok(tests.length > 0, `${lanePath} tests the upstream conclusion`);
    assert.deepEqual([...new Set(tests)].sort(), [...conclusions].sort(), lanePath);
  }
});

test("left-out lane runs take no place: four live runs fill the 3 places and one waits, deferred", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { reruns, outputs } = await reconcile({
    pulls: [pr(1), pr(2), pr(3), pr(4)],
    runs: [
      doneChecks(101, 1, "2026-10-19T17:00:00Z"),
      doneChecks(102, 2, "2026-10-19T17:10:00Z"),
      doneChecks(103, 3, "2026-10-19T17:20:00Z"),
      doneChecks(104, 4, "2026-10-19T17:30:00Z"),
      verifyRun(279, { created: "2026-10-19T15:00:00Z" }),
      verifyRun(280, { created: "2026-10-19T16:00:00Z" }),
      verifyRun(281, { created: "2026-10-19T17:00:04Z" }),
      verifyRun(282, { created: "2026-10-19T17:10:04Z" }),
      verifyRun(283, { created: "2026-10-19T17:20:04Z" }),
      verifyRun(284, { created: "2026-10-19T17:30:04Z" }),
    ],
  });
  assert.deepEqual(reruns, [281, 282, 283]);
  assert.deepEqual(deferredLanes(log), [284]);
  assert.deepEqual(supersededLanes(log), [279, 280]);
  assert.equal(outputs.clean, "", "a deferred live run keeps the pacer running the next tick");
});

test("a non-operational Actions status records nothing", async () => {
  const { outputs, calls } = await reconcile({ pulls: [], runs: [verifyRun(201)], status: statusWith("major_outage") });
  assert.deepEqual(calls, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

const verifyDay = (count, lost) =>
  Array.from(
    { length: count },
    (_, i) =>
      lost.get(i) ?? {
        ...run(10_000 + i, MAIN_TIP, { path: VERIFY, event: "workflow_run", conclusion: "success", created: new Date(NOW - ((count - i) * 24 * 3_600_000) / count).toISOString().replace(/\.\d{3}Z$/, "Z") }),
        head_branch: "main",
      },
  );

const lostDay = (count) =>
  Array.from({ length: count }, (_, i) => verifyRun(1000 + i, { created: new Date(Date.parse("2026-10-19T00:00:00Z") + i * 60_000).toISOString().replace(/\.\d{3}Z$/, "Z") }));
const lostQueries = (calls) => calls.filter((c) => c.includes("/workflows/pr-verify.yml/runs?") && c.includes("&status=cancelled&"));

test("a lost-run listing of 150 runs over 2 pages is read in full", async () => {
  const { code, reruns, calls } = await reconcile({ pulls: [], runs: lostDay(150) });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [1000, 1001, 1002]);
  assert.equal(lostQueries(calls).length, 2);
});

test("700 succeeded verify runs and 2 lost ones plan the 2 lost runs without hitting the page cap", async () => {
  const { code, reruns, outputs, calls } = await reconcile({
    pulls: [],
    runs: [...verifyDay(700, new Map()), verifyRun(201), verifyRun(202, { created: "2026-10-19T19:00:00Z" })],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201, 202]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, `reconcile-rerun-202-2-${MAIN_TIP}`, ""]);
  assert.ok(calls.filter((c) => !c.includes("&status=success&")).every((c) => !c.includes("&page=2")));
});

test("with 700 succeeded runs listed, verify re-runs already queued or in progress still take places", async () => {
  const { code, reruns } = await reconcile({
    pulls: [],
    runs: [
      ...verifyDay(700, new Map()),
      verifyRun(209, { status: "in_progress", attempt: 2 }),
      verifyRun(210, { status: "queued", attempt: 2 }),
      verifyRun(201),
      verifyRun(202, { created: "2026-10-19T19:00:00Z" }),
    ],
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201]);
});

test("verify re-runs that start while the listing is read still take places", async () => {
  const queued = [209, 210, 211].map((id) => verifyRun(id, { status: "queued", attempt: 2 }));
  const { code, reruns } = await reconcile({
    pulls: [],
    runs: [...queued, verifyRun(201)],
    github: (g) => async (method, path, body) => {
      if (path.startsWith(`/repos/${REPO}/actions/runs?created=`) && path.includes("&status=queued&")) {
        for (const r of queued) {
          r.status = "in_progress";
        }
      }
      return g(method, path, body);
    },
  });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
});

const laneMix = () => [
  verifyRun(201),
  verifyRun(202, { created: "2026-10-19T19:00:00Z" }),
  verifyRun(209, { status: "in_progress", attempt: 2 }),
  mainReviewRun(309, { status: "queued", attempt: 2 }),
  run(500, sha(5), { path: CHECKS, status: "in_progress" }),
];
const repoWide = (calls) => calls.filter((c) => c.startsWith(`GET /repos/${REPO}/actions/runs?created=`));
const perLane = (calls) => calls.filter((c) => /\/actions\/workflows\/pr-(verify|review-main)\.yml\/runs\?/.test(c) && !c.includes("&status=success&"));
const overfull = (g) => async (method, apiPath, body) => {
  const answer = await g(method, apiPath, body);
  return apiPath.startsWith(`/repos/${REPO}/actions/runs?created=`) ? { ...answer, total_count: 101 } : answer;
};

test("the near-empty statuses are listed once repository-wide and split by lane, deciding as the per-lane listings do", async () => {
  const shared = await reconcile({ pulls: [], runs: laneMix(), carry: null });
  const fallback = await reconcile({ pulls: [], runs: laneMix(), carry: null, github: overfull });
  for (const [label, result] of Object.entries({ shared, fallback })) {
    assert.equal(result.code, 0, label);
    assert.deepEqual(result.reruns, [201], label);
    assert.deepEqual(records(result.outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""], label);
  }
  assert.deepEqual(shared.settled, fallback.settled);
  assert.equal(repoWide(shared.calls).length, 7, "one listing per shared status");
  assert.equal(perLane(shared.calls).length, 4, "cancelled and failure for each of 2 lanes");
  assert.equal(repoWide(fallback.calls).length, 7);
  assert.equal(perLane(fallback.calls).length, 18, "a listing past one page is read per lane, 9 statuses for each of 2 lanes");
});

test("a repository-wide listing that fails is read per lane, and a rate limit on it stops the run", async () => {
  const failing = (error) => (g) => async (method, apiPath, body) => {
    if (apiPath.startsWith(`/repos/${REPO}/actions/runs?created=`) && apiPath.includes("&status=in_progress&")) {
      throw error;
    }
    return g(method, apiPath, body);
  };
  const failed = await reconcile({ pulls: [], runs: laneMix(), github: failing(new GitHubError(502, "bad gateway")) });
  assert.equal(failed.code, 0);
  assert.deepEqual(failed.reruns, [201]);
  assert.equal(perLane(failed.calls).filter((c) => c.includes("&status=in_progress&")).length, 2);
  const limited = await reconcile({ pulls: [], runs: laneMix(), github: failing(new GitHubError(429, "rate limited")) });
  assert.equal(limited.code, 1);
  assert.deepEqual(limited.reruns, []);
});

test("a lane listing past the page cap is a failure, and nothing is called lost", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code, reruns } = await reconcile({ pulls: [], runs: lostDay(501) });
  const lines = log.mock.calls.map((c) => String(c.arguments[0]));
  assert.equal(code, 1);
  assert.deepEqual(reruns, []);
  assert.ok(lines.some((l) => l.startsWith("::error title=reconcile::.github/workflows/pr-verify.yml:") && l.includes("has more than 5 pages")));
  assert.ok(!lines.includes("reconcile: nothing lost"));
  assert.ok(lines.includes("reconcile: 1 listings failed; what was lost is unknown"));
});

test("act says why it exits 1 when the plan recorded listing failures", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code } = await reconcile({ pulls: [], runs: lostDay(501) });
  const errors = log.mock.calls.map((c) => String(c.arguments[0])).filter((l) => l.startsWith("::error title=reconcile::the plan step"));
  assert.equal(code, 1);
  assert.deepEqual(errors, ["::error title=reconcile::the plan step recorded 1 listing failures and 0 re-runs failed; see the Find lost runs step"]);
});

const failed = (id, head, { jobs = INFRA_JOBS, attempt = 1, updated = "2026-10-19T19:30:00Z", ...opts } = {}) =>
  run(id, head, { conclusion: "failure", jobs, attempt, updated, ...opts });

test("an infra-only failed run has its failed jobs re-run", async () => {
  const { code, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1))] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [101]);
  assert.deepEqual(reruns, []);
});

test("a run with a real failure at attempt 1 has its failed jobs re-run once", async () => {
  const runs = [failed(101, sha(1), { jobs: MIXED_JOBS, updated: "2026-10-19T19:59:00Z" }), failed(102, sha(2), { path: WINDOWS, jobs: MIXED_JOBS })];
  const { code, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1), pr(2)], runs, upstream: { [NPM_STATUS_URL]: NPM_DOWN, [GITHUB_STATUS_URL]: GITHUB_OK } });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [101, 102]);
  assert.deepEqual(reruns, []);
});

test("a run with a real failure at attempt 2, or older than the lookback, is not re-run", async () => {
  const runs = [failed(101, sha(1), { jobs: MIXED_JOBS, attempt: 2 }), failed(102, sha(2), { jobs: MIXED_JOBS, created: "2026-10-18T19:00:00Z" })];
  const { code, calls } = await reconcile({ pulls: [pr(1), pr(2)], runs });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
});

test("a failed run at attempt 2 whose failed job's steps did not list is not re-run as infra", async () => {
  const cut = [{ name: "Check out", status: "completed", conclusion: "success" }];
  for (const steps of [[], cut]) {
    const jobs = [{ name: "Lint Repo", conclusion: "failure", runner_id: 7, steps }];
    const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs, attempt: 2 })] });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  }
});

test("a failed run whose cut job lost its runner is re-run as infra, from the job's annotations", async () => {
  const steps = [
    { name: "Set up job", status: "completed", conclusion: "success" },
    { name: "Run the suites", status: "in_progress", conclusion: null },
  ];
  const lost = { id: 77, name: "Lint Repo", status: "completed", conclusion: "failure", runner_id: 7, steps };
  const message = "The hosted runner: GitHub Actions 7 lost communication with the server.";
  const upstream = { [NPM_STATUS_URL]: NPM_DOWN, [GITHUB_STATUS_URL]: GITHUB_OK };
  const { failedJobReruns, calls } = await reconcile({
    pulls: [pr(1)],
    runs: [failed(101, sha(1), { jobs: [{ ...lost, notes: [{ annotation_level: "failure", message }] }], updated: "2026-10-19T19:00:00Z" })],
    upstream,
  });
  assert.deepEqual(failedJobReruns, []);
  assert.ok(calls.includes(`GET /repos/${REPO}/check-runs/77/annotations?per_page=100`));
  const { failedJobReruns: plain } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: [lost], updated: "2026-10-19T19:00:00Z" })], upstream });
  assert.deepEqual(plain, [101]);
});

test("a run where only ci-status failed is not re-run", async () => {
  const jobs = [
    { name: "Lint Repo", conclusion: "success", steps: [] },
    { name: "ci-status", conclusion: "failure", steps: [{ name: "Check the pull request contract", conclusion: "failure" }] },
  ];
  const { calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs })] });
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
});

test("a run with a real failure re-run since the listing is left alone", async () => {
  const { failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: MIXED_JOBS })], github: rerunSinceListing(101) });
  assert.deepEqual(failedJobReruns, []);
});

test("an infra-only run already at attempt 2 is not re-run again", async () => {
  for (const attempt of [2, 3]) {
    const { calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { attempt, updated: "2026-10-19T19:00:00Z" })] });
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), [], `attempt ${attempt}`);
  }
});

test("an infra-only run waits 15 minutes after attempt 1", async () => {
  const cases = [
    ["2026-10-19T19:50:00Z", []],
    ["2026-10-19T19:44:00Z", [101]],
  ];
  for (const [updated, expected] of cases) {
    const { failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { updated })] });
    assert.deepEqual(failedJobReruns, expected, `attempt 1 ended ${updated}`);
  }
});

test("an infra-only run waits while npm or GitHub reports an incident, or either page is unreadable", async () => {
  const upstreams = [
    { [NPM_STATUS_URL]: NPM_DOWN, [GITHUB_STATUS_URL]: GITHUB_OK },
    { [NPM_STATUS_URL]: NPM_OK, [GITHUB_STATUS_URL]: { ...GITHUB_OK, status: { indicator: "minor" } } },
    { [NPM_STATUS_URL]: new Error("fetch failed"), [GITHUB_STATUS_URL]: GITHUB_OK },
    { [NPM_STATUS_URL]: NPM_OK, [GITHUB_STATUS_URL]: {} },
  ];
  for (const upstream of upstreams) {
    const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1))], upstream });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  }
});

test("a status-page indicator holding a newline and a workflow command logs no command line", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const injected = "minor\n::set-output name=plan::x\r::warning::y";
  const upstream = { [NPM_STATUS_URL]: { ...NPM_OK, status: { indicator: injected } }, [GITHUB_STATUS_URL]: GITHUB_OK };
  const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1))], upstream });
  const lines = log.mock.calls.flatMap((c) => String(c.arguments[0]).split(/\r\n|\r|\n/));
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.deepEqual(lines.filter((l) => l.startsWith("::")), []);
  assert.ok(lines.includes("reconcile: #1: run 101 (.github/workflows/pr-require-checks.yml) failed on infra only; waiting, status.npmjs.org shows minor ::set-output name=plan::x ::warning::y"));
});

test("an upstream incident does not hold back a lost run's re-run", async () => {
  const upstream = { [NPM_STATUS_URL]: NPM_DOWN, [GITHUB_STATUS_URL]: GITHUB_OK };
  const { reruns, failedJobReruns } = await reconcile({ pulls: [pr(1), pr(2)], runs: [run(101, sha(1)), failed(102, sha(2))], upstream });
  assert.deepEqual(reruns, [101]);
  assert.deepEqual(failedJobReruns, []);
});

test("an infra-only run re-run since the listing is left alone", async () => {
  const { failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1))], github: rerunSinceListing(101) });
  assert.deepEqual(failedJobReruns, []);
});

test("a failed contract-only run on top of an infra-only run does not hide it", async () => {
  const contract = failed(102, sha(1), { jobs: fixture("jobs-39716948399.json").jobs, created: "2026-10-19T18:59:57Z" });
  const { failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1)), contract] });
  assert.deepEqual(failedJobReruns, [101]);
});

test("a re-run still going under a newer failed contract-only run takes a place under the cap", async () => {
  const contract = failed(102, sha(1), { jobs: fixture("jobs-39716948399.json").jobs, created: "2026-10-19T18:59:57Z" });
  const runs = [run(101, sha(1), { status: "in_progress", attempt: 2 }), contract, run(201, sha(2)), run(202, sha(3)), run(203, sha(4))];
  const { reruns, failedJobReruns } = await reconcile({ pulls: [pr(1), pr(2), pr(3), pr(4)], runs });
  assert.deepEqual(reruns, [201, 202]);
  assert.deepEqual(failedJobReruns, []);
});

const INTAKE = ".github/workflows/intake-triage.yml";
const intakeJob = (name, conclusion) => ({ id: name.length * 1000 + 7, name, status: "completed", conclusion, steps: [] });
const LABEL_FAILED = [
  intakeJob("Kill Switch", "success"),
  intakeJob("Born Triaged", "success"),
  intakeJob("Intake Triage / triage", "success"),
  intakeJob("Intake Label Needs Triage / label", "failure"),
];
const intakeRun = (id, opts = {}) => run(id, MAIN_TIP, { path: INTAKE, event: "issues", conclusion: "failure", jobs: LABEL_FAILED, ...opts });

const FEEDBACK = ".github/workflows/pr-dispatch-feedback.yml";
const verdictJob = (failedStep = VERDICT_STOP_STEP, { name = "Post Verify Notes", conclusion = "failure" } = {}) => ({
  id: 4007,
  name,
  status: "completed",
  conclusion,
  steps: [
    { name: "Set up job", status: "completed", conclusion: "success" },
    { name: "Check the kill switch", status: "completed", conclusion: "success" },
    { name: VERDICT_STOP_STEP, status: "completed", conclusion: failedStep === VERDICT_STOP_STEP ? "failure" : "skipped" },
    { name: "Download the verdict", status: "completed", conclusion: failedStep === "Download the verdict" ? "failure" : "skipped" },
    { name: "Complete job", status: "completed", conclusion: "success" },
  ],
});
const SWITCHED = [verdictJob(), { id: 4008, name: "Dispatch", status: "completed", conclusion: "skipped", steps: [] }];
const verdictRun = (id, opts = {}) => run(id, MAIN_TIP, { path: FEEDBACK, event: "workflow_run", conclusion: "failure", jobs: SWITCHED, ...opts });

test("a verdict the kill switch kept from its PR is applied once the switch lifts", async () => {
  const { code, failedJobReruns, reruns } = await reconcile({ pulls: [], runs: [verdictRun(401)] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [401]);
  assert.deepEqual(reruns, []);
});

test("a stopped verdict from before the job rename, its job named post-verify-notes, is applied the same way", async () => {
  const jobs = [verdictJob(VERDICT_STOP_STEP, { name: "post-verify-notes" }), { id: 4008, name: "dispatch", status: "completed", conclusion: "skipped", steps: [] }];
  const { code, failedJobReruns } = await reconcile({ pulls: [], runs: [verdictRun(401, { jobs })] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [401]);
});

test("a plan that re-runs a stopped verdict asks for the deferral marker, and one that does not leaves it", async () => {
  assert.equal((await reconcile({ pulls: [], runs: [verdictRun(401)] })).outputs.deferral, "true");
  assert.equal((await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))] })).outputs.deferral, "");
});

test("only a plan that read every listing writes clean", async (t) => {
  t.mock.method(console, "log", () => {});
  assert.equal((await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))] })).outputs.clean, "true");
  assert.equal((await reconcile({ pulls: [], runs: lostDay(501) })).outputs.clean, "", "a listing past the page cap");
  assert.equal((await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1))], env: { KILL_SWITCH: "" } })).outputs.clean, "", "the kill switch");
  assert.equal((await reconcile({ pulls: [], runs: [verifyRun(201)], status: statusWith("major_outage") })).outputs.clean, "", "an Actions outage");
});

test("the marker upload comes after the plan and before the act step, kept longer than the record", () => {
  const text = readFileSync(new URL("../../workflows/maintenance-reconcile-lost-runs.yml", import.meta.url), "utf8");
  const mark = text.indexOf("      - name: Mark the deferred verdicts\n");
  assert.ok(text.indexOf("      - name: Find lost runs\n") < mark && mark < text.indexOf("      - name: Re-run lost runs\n"));
  const step = text.slice(mark, text.indexOf("\n\n", mark));
  assert.match(step, /if: steps\.plan\.outputs\.deferral == 'true'\n/);
  assert.match(step, /name: pr-feedback-deferral\n/);
  assert.match(step, /retention-days: 2$/);
  assert.match(text, /- name: Re-run lost runs\n {8}if: \(steps\.reset\.outputs\.due != 'false' && steps\.pace\.outputs\.paced != 'true' && steps\.recent\.outputs\.skip != 'true'\) \|\| steps\.recent\.outputs\.followup == 'true'\n/);
});

test("while the kill switch is on, no stopped verdict is read or re-run", async () => {
  const { code, calls } = await reconcile({ pulls: [], runs: [verdictRun(401)], env: { KILL_SWITCH: "" } });
  assert.equal(code, 0);
  assert.deepEqual(calls, []);
});

test("a verdict run that failed anywhere but the kill-switch step, or at attempt 2, is left alone", async () => {
  const runs = [
    verdictRun(401, { jobs: [verdictJob("Download the verdict")] }),
    verdictRun(402, { jobs: [verdictJob(), { id: 4009, name: "Dispatch", status: "completed", conclusion: "failure", steps: [] }] }),
    verdictRun(403, { jobs: [verdictJob(VERDICT_STOP_STEP, { name: "Rerun CI Status" })] }),
    verdictRun(404, { attempt: 2 }),
    verdictRun(405, { created: "2026-10-18T19:00:00Z" }),
    verdictRun(406, { jobs: [] }),
  ];
  const { failedJobReruns, calls } = await reconcile({ pulls: [], runs });
  assert.deepEqual(failedJobReruns, []);
  assert.equal(calls.filter((c) => c.startsWith("POST ")).length, 0);
});

test("post-verify-notes still fails at the kill-switch step the reconciler matches on a listed verdict, before downloading it", () => {
  const job = verifyLegs("pr-dispatch-feedback.yml").find(({ name }) => name === "post-verify-notes");
  const steps = legSteps(job?.body ?? "");
  const stop = steps.findIndex((s) => s.startsWith(`      - name: ${VERDICT_STOP_STEP}\n`));
  assert.ok(stop > 0, "the kill-switch stop step is in the job");
  assert.match(steps[stop - 1], /^ {6}- name: Check the kill switch\n/);
  assert.match(steps[stop], /if: steps\.list\.outputs\.name != '' && steps\.kill\.outputs\.proceed != 'true' && github\.event\.workflow_run\.conclusion == 'success'\n/);
  assert.match(steps[stop], /\n {10}exit 1\n/);
  assert.match(steps[stop + 1], /^ {6}- name: Download the verdict\n/);
});

test("a stopped verdict re-run since the listing is left alone", async () => {
  const { failedJobReruns } = await reconcile({ pulls: [], runs: [verdictRun(401)], github: rerunSinceListing(401) });
  assert.deepEqual(failedJobReruns, []);
});

test("each re-run that makes attempt 2 of pr-require-checks is recorded before it is made", async () => {
  const runs = [run(101, sha(1)), failed(102, sha(2), { jobs: MIXED_JOBS }), failed(103, sha(3))];
  const { code, outputs, reruns, failedJobReruns, planWrites } = await reconcile({ pulls: [pr(1), pr(2), pr(3)], runs });
  assert.equal(code, 0);
  assert.equal(planWrites, 0);
  assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, `reconcile-rerun-103-2-${sha(3)}`, `reconcile-rerun-102-2-${sha(2)}`]);
  assert.deepEqual(reruns, [101]);
  assert.deepEqual(failedJobReruns, [103, 102]);
});

test("a pr-test-platforms re-run is not recorded", async () => {
  const { code, outputs, reruns } = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1), { path: WINDOWS })] });
  assert.equal(code, 0);
  assert.deepEqual(records(outputs), ["", "", ""]);
  assert.deepEqual(reruns, [101]);
});

test("a CI set with no stopped review carries one record, so the cap of 3 bounds the records at 3", async () => {
  const runs = [1, 2, 3, 4].flatMap((n) => [run(100 + n, sha(n)), run(200 + n, sha(n), { path: WINDOWS })]);
  const { code, outputs, reruns } = await reconcile({ pulls: [pr(1), pr(2), pr(3), pr(4)], runs: [...runs, verifyRun(301)] });
  assert.equal(code, 0);
  assert.deepEqual(records(outputs), [1, 2, 3].map((n) => `reconcile-rerun-${100 + n}-2-${sha(n)}`));
  assert.deepEqual(reruns.sort(), [101, 102, 103, 201, 202, 203]);
});

const LANE = "melodic-automation-lanes[bot]";
const PASS_RUN = 701;
const PASS_STARTED = "2026-10-19T19:30:00Z";
const PASS_EXPIRES = "2026-10-20T19:30:00.000Z";
const FIX_1_DIGEST = "fe65f143bd3d5845";
const COMMENT_PAGE = "comments(first: 100)";
const prefilterIssue = (query, { comments = [], ...issue }) => (query.includes(COMMENT_PAGE) ? { ...issue, comments: { totalCount: comments.length, nodes: comments } } : issue);

function specChanged({ edited, updated = edited ?? "2026-10-19T00:00:00Z", attempt = 1, started = "2026-10-19T19:10:00Z", pass = true, digest = false, number = 1, extra = 0 } = {}) {
  const head = sha(number);
  const checks = { ...run(601, head, { conclusion: "success", attempt }), run_started_at: started, repository: { full_name: REPO } };
  const judged = { ...verifyRun(PASS_RUN, { conclusion: "success" }), repository: { full_name: REPO }, run_started_at: PASS_STARTED, jobs: [] };
  const name = `pr-verify-${number}-${head}-pass${digest ? `-${FIX_1_DIGEST}` : ""}`;
  const issue = {
    number: 7,
    repository: { nameWithOwner: REPO },
    body: "the spec",
    lastEditedAt: edited,
    author: { __typename: "User", login: "maintainer", databaseId: 100 },
    editor: edited ? { __typename: "User", login: "maintainer", databaseId: 100 } : null,
    comments: { totalCount: 0, nodes: [] },
  };
  const pull = { ...pr(number), user: { id: 9, login: LANE, type: "Bot" }, base: { ref: "main", sha: "b".repeat(40) } };
  const specReads = [];
  const prefilterReads = [];
  const passReads = [];
  const wrap = (github) => async (method, apiPath, body) => {
    if (apiPath === `/repos/${REPO}/commits/${head}/pulls?per_page=100&page=1`) return [pull];
    if (new RegExp(`^/repos/${REPO}/actions/runs/60[0-9]/attempts/[0-9]+/jobs\\?per_page=100$`).test(apiPath)) {
      return { total_count: 1, jobs: [{ id: 1, name: "ci-status", conclusion: "success", steps: [{ name: "Note a draft", conclusion: "skipped" }] }] };
    }
    const named = /\/actions\/artifacts\?name=([^&]+)&per_page=100(&page=1)?$/.exec(apiPath);
    if (named && !named[2]) passReads.push(apiPath);
    if (named) {
      const artifacts = pass && decodeURIComponent(named[1]) === name ? [{ name, expired: false, expires_at: PASS_EXPIRES, workflow_run: { id: PASS_RUN } }] : [];
      return { total_count: artifacts.length + extra, artifacts };
    }
    if (apiPath === `/repos/${REPO}/compare/${MAIN_TIP}...main`) return { status: "ahead" };
    if (apiPath === "/graphql" && !body.variables) {
      prefilterReads.push(body.query);
      const node = prefilterIssue(body.query, { updatedAt: updated, lastEditedAt: edited ?? null, repository: { nameWithOwner: REPO } });
      return { data: { repository: { p0: { body: "", lastEditedAt: null, closingIssuesReferences: { totalCount: 1, nodes: [node] } } } } };
    }
    if (apiPath === "/graphql") {
      specReads.push(body.variables.number);
      return { data: { repository: { pullRequest: { body: "", createdAt: "2026-10-19T00:00:00Z", lastEditedAt: null, editor: null, closingIssuesReferences: { totalCount: 1, nodes: [issue] } } } } };
    }
    return github(method, apiPath, body);
  };
  return { setup: { pulls: [pr(number)], runs: [checks, judged], github: wrap }, specReads, prefilterReads, passReads };
}

async function withTrustedList(fn) {
  const dir = tempDir("reconcile-actors-");
  try {
    const actors = path.join(dir, "trusted-actors.json");
    writeFileSync(actors, JSON.stringify({ version: 1, actors: [{ id: 100, login: "maintainer", kind: "human" }] }));
    return await fn({ TRUSTED_ACTORS_PATH: actors, LANE_IDENTITY: LANE });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("a pass the spec changed under re-runs the head's passed checks once, with a record", async () => {
  await withTrustedList(async (env) => {
    const { code, outputs, reruns } = await reconcile({ ...specChanged({ edited: "2026-10-19T19:45:00Z" }).setup, env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, [601]);
    assert.equal(outputs["record-1"], `reconcile-rerun-601-2-${sha(1)}`);
    const digested = specChanged({ edited: "2026-10-19T19:45:00Z", digest: true });
    assert.deepEqual((await reconcile({ ...digested.setup, env })).reruns, []);
    assert.ok(digested.passReads.every((apiPath) => !apiPath.includes(FIX_1_DIGEST)));
  });
});

test("a pass the spec changed under at attempt 2 re-runs the checks again, recorded at attempt 3", async () => {
  await withTrustedList(async (env) => {
    const { code, outputs, reruns } = await reconcile({ ...specChanged({ edited: "2026-10-19T19:45:00Z", attempt: 2 }).setup, env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, [601]);
    assert.equal(outputs["record-1"], `reconcile-rerun-601-3-${sha(1)}`);
  });
});

test("a pass from before the checks run's attempt 2 started re-runs nothing while pr-verify judges it", async () => {
  await withTrustedList(async (env) => {
    const dir = tempDir("reconcile-summary-");
    try {
      const summary = path.join(dir, "summary.md");
      writeFileSync(summary, "");
      const { setup, specReads } = specChanged({ edited: "2026-10-19T19:45:00Z", attempt: 2, started: "2026-10-19T19:40:00Z" });
      const { code, outputs, reruns } = await reconcile({ ...setup, env: { ...env, GITHUB_STEP_SUMMARY: summary } });
      assert.equal(code, 0);
      assert.deepEqual(reruns, []);
      assert.equal(outputs["record-1"] ?? "", "");
      assert.deepEqual(specReads, [], "no full spec read for a head still being judged");
      assert.match(readFileSync(summary, "utf8"), /#1: run 601 \(\.github\/workflows\/pr-require-checks\.yml\) attempt 2 has no pass since it started; waiting for pr-verify's verdict on it/);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

test("a pass the spec changed under at attempt 3, the cap, re-runs nothing and is named for a person", async () => {
  await withTrustedList(async (env) => {
    const dir = tempDir("reconcile-summary-");
    try {
      const summary = path.join(dir, "summary.md");
      writeFileSync(summary, "");
      const { code, outputs, reruns } = await reconcile({ ...specChanged({ edited: "2026-10-19T19:45:00Z", attempt: 3 }).setup, env: { ...env, GITHUB_STEP_SUMMARY: summary } });
      assert.equal(code, 0);
      assert.deepEqual(reruns, []);
      assert.equal(outputs["record-1"] ?? "", "");
      assert.match(readFileSync(summary, "utf8"), /#1: run 601 \(\.github\/workflows\/pr-require-checks\.yml\) is at attempt 3, the most this workflow records, and its spec changed after the pass; a person re-runs it/);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});

test("a pass judged after the spec's last change, or no pass, re-runs nothing", async () => {
  await withTrustedList(async (env) => {
    const cases = {
      "edited before the pass": [{ edited: "2026-10-19T19:15:00Z" }, [], 2, 2],
      "never edited": [{ edited: null }, [], 1, 0],
      "updated, but no spec change": [{ edited: "2026-10-19T19:15:00Z", updated: "2026-10-19T19:45:00Z" }, [1], 2, 2],
      "past the cap at attempt 4": [{ edited: "2026-10-19T19:45:00Z", attempt: 4 }, [], 0, 0],
      "no pass at the head": [{ edited: "2026-10-19T19:45:00Z", pass: false }, [], 1, 2],
    };
    for (const [label, [options, read, prefiltered, artifacts]] of Object.entries(cases)) {
      const { setup, specReads, prefilterReads, passReads } = specChanged(options);
      const { code, reruns } = await reconcile({ ...setup, env });
      assert.equal(code, 0, label);
      assert.deepEqual(reruns, [], label);
      assert.deepEqual(specReads, read, label);
      assert.equal(prefilterReads.length, prefiltered, label);
      assert.equal(passReads.length, artifacts, label);
    }
  });
});

const passCarry = (started = PASS_STARTED, expires = PASS_EXPIRES) => ({ pr: 1, head: sha(1), runs: [{ id: PASS_RUN, started_at: started }], expires_at: expires });
const passRunReads = (calls) => calls.filter((c) => c === `GET /repos/${REPO}/actions/runs/${PASS_RUN}`).length;
const EDITED_BEFORE_PASS = "2026-10-19T19:15:00Z";

test("a whole pass read is carried, and the next pass pre-filters the head on it without reading its passes", async () => {
  await withTrustedList(async (env) => {
    const first = specChanged({ edited: EDITED_BEFORE_PASS });
    const read = await reconcile({ ...first.setup, env, carry: null });
    assert.equal(read.code, 0);
    assert.deepEqual(read.reruns, []);
    assert.equal(first.passReads.length, 2, "the pass and pass-notes listings");
    assert.equal(passRunReads(read.calls), 1);
    assert.deepEqual(read.settled.passes, [passCarry()]);
    const second = specChanged({ edited: EDITED_BEFORE_PASS });
    const carried = await reconcile({ ...second.setup, env, carry: carryOf([], SETTLED_VERSION, [], [passCarry()]) });
    assert.equal(carried.code, 0);
    assert.deepEqual(carried.reruns, []);
    assert.equal(second.passReads.length, 0, "no pass listing");
    assert.equal(passRunReads(carried.calls), 0, "no pass run read");
    assert.deepEqual(second.specReads, []);
    assert.deepEqual(carried.settled.passes, [passCarry()], "the carried read is carried again");
  });
});

test("a carried pass read the pre-filter keeps is read again live and decides as a live read does", async () => {
  await withTrustedList(async (env) => {
    const moved = specChanged({ edited: "2026-10-19T19:45:00Z" });
    const rerun = await reconcile({ ...moved.setup, env, carry: carryOf([], SETTLED_VERSION, [], [passCarry()]) });
    assert.deepEqual(rerun.reruns, [601]);
    assert.equal(moved.passReads.length, 2);
    const uncarried = await reconcile({ ...specChanged({ edited: "2026-10-19T19:45:00Z" }).setup, env, carry: null });
    assert.deepEqual(uncarried.reruns, [601]);
    assert.equal(passRunReads(rerun.calls), passRunReads(uncarried.calls), "the live read reads run 701 as a pass with no carry does");
    const stale = specChanged({ edited: EDITED_BEFORE_PASS });
    const dropped = await reconcile({ ...stale.setup, env, carry: carryOf([], SETTLED_VERSION, [], [passCarry("2026-10-19T19:00:00Z")]) });
    assert.deepEqual(dropped.reruns, []);
    assert.deepEqual(stale.specReads, []);
    assert.equal(stale.passReads.length, 2);
    assert.deepEqual(dropped.settled.passes, [passCarry()], "the live read replaces the stale one");
  });
});

test("an expired carried pass, no carried passes, or a listing that is not whole reads the passes as before", async () => {
  await withTrustedList(async (env) => {
    const expired = specChanged({ edited: EDITED_BEFORE_PASS });
    const listed = await reconcile({ ...expired.setup, env, carry: carryOf([], SETTLED_VERSION, [], [passCarry(PASS_STARTED, "2026-10-19T19:59:00.000Z")]) });
    assert.deepEqual(listed.reruns, []);
    assert.equal(expired.passReads.length, 2);
    assert.equal(passRunReads(listed.calls), 0);
    const none = specChanged({ edited: EDITED_BEFORE_PASS });
    const plain = await reconcile({ ...none.setup, env, carry: carryOf([]) });
    assert.deepEqual(plain.reruns, []);
    assert.equal(none.passReads.length, 2);
    assert.equal(passRunReads(plain.calls), 1);
    const partial = specChanged({ edited: EDITED_BEFORE_PASS, extra: 1 });
    const cut = await reconcile({ ...partial.setup, env, carry: null });
    assert.deepEqual(cut.reruns, []);
    assert.deepEqual(cut.settled.passes, [], "a listing that is not whole is not carried");
  });
});

test("a pull request past TOO_OLD_DAYS whose head has no verdict re-runs its passed checks once, with a record", async () => {
  await withTrustedList(async (env) => {
    const old = (created, pass = false) => {
      const { setup } = specChanged({ edited: null, pass });
      return { ...setup, pulls: [{ ...pr(1), created_at: created }] };
    };
    const { code, outputs, reruns } = await reconcile({ ...old("2026-07-27T23:00:00Z"), env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, [601]);
    assert.equal(outputs["record-1"], `reconcile-rerun-601-2-${sha(1)}`);
    assert.deepEqual((await reconcile({ ...old("2026-08-01T00:00:00Z"), env })).reruns, [], "79 days old");
    assert.deepEqual((await reconcile({ ...old("2026-07-27T23:00:00Z", true), env })).reruns, [], "a pass at the head");
  });
});

test("a pull request past TOO_OLD_DAYS whose checks run is at attempt 2 re-runs nothing", async () => {
  await withTrustedList(async (env) => {
    const { setup } = specChanged({ edited: null, pass: false, attempt: 2, started: "2026-10-19T19:40:00Z" });
    const { code, outputs, reruns } = await reconcile({ ...setup, pulls: [{ ...pr(1), created_at: "2026-07-27T23:00:00Z" }], env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    assert.equal(outputs["record-1"] ?? "", "");
  });
});

test("TOO_OLD_DAYS is the gate's", () => {
  const gate = readFileSync(new URL("../../../plugins/source-control/skills/babysit-prs/scripts/babysit_verify_evidence.py", import.meta.url), "utf8");
  assert.equal(Number(/^TOO_OLD_DAYS = ([0-9]+)$/m.exec(gate)?.[1]), TOO_OLD_DAYS);
});

test("a spec edited after a pass is caught when a label or body edit started a newer checks run after the edit", async () => {
  await withTrustedList(async (env) => {
    const { setup, specReads } = specChanged({ edited: "2026-10-19T19:45:00Z" });
    const newer = { ...run(602, sha(1), { conclusion: "success", created: "2026-10-19T19:50:00Z" }), repository: { full_name: REPO } };
    const { code, reruns } = await reconcile({ ...setup, runs: [...setup.runs, newer], env });
    assert.equal(code, 0);
    assert.deepEqual(specReads, [1]);
    assert.deepEqual(reruns, [602]);
  });
});

test("passed heads whose spec nobody touched since their checks ran cost one GraphQL query and no pass reads", async () => {
  await withTrustedList(async (env) => {
    const numbers = [1, 2, 3, 4, 5];
    const untouched = { updatedAt: "2026-10-19T00:00:00Z", lastEditedAt: null, repository: { nameWithOwner: REPO } };
    const reads = [];
    const wrap = (github) => async (method, apiPath, body) => {
      reads.push(`${method} ${apiPath}`);
      if (apiPath.includes("/actions/artifacts?")) return { artifacts: [] };
      if (apiPath === "/graphql") {
        const node = prefilterIssue(body.query, untouched);
        return { data: { repository: Object.fromEntries(numbers.map((_, i) => [`p${i}`, { body: "", lastEditedAt: null, closingIssuesReferences: { totalCount: 1, nodes: [node] } }])) } };
      }
      return github(method, apiPath, body);
    };
    const runs = numbers.map((n) => run(600 + n, sha(n), { conclusion: "success" }));
    const { code, reruns } = await reconcile({ pulls: numbers.map((n) => pr(n)), runs, github: wrap, env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
    const count = (part) => reads.filter((r) => r.includes(part)).length;
    assert.equal(count("/actions/artifacts?"), 0);
    assert.equal(count("POST /graphql"), 1);
    assert.equal(
      reads.length,
      1 + numbers.length + 3 * 2 + 7 + 3 + 1 + 1,
      "the pulls page, one run listing per head, the cancelled and failure listings for each of pr-verify, pr-review-main and pr-rate-merge-risk, one repository-wide listing for each of the other seven statuses, one held-run listing for each of pr-verify, pr-review-main and pr-rate-merge-risk, one stopped-verdict listing and the one pre-filter query",
    );
  });
});

test("the pre-filter reads every candidate in one GraphQL query and keeps only a spec that moved", async () => {
  const PASS = "2026-10-19T19:30:00Z";
  const before = "2026-10-19T19:00:00Z";
  const after = "2026-10-19T20:00:00Z";
  const answers = (query) => {
    const closes = (updatedAt, comments) => ({
      body: "",
      lastEditedAt: null,
      closingIssuesReferences: { totalCount: 1, nodes: [prefilterIssue(query, { updatedAt, lastEditedAt: null, comments, repository: { nameWithOwner: REPO } })] },
    });
    return {
      p0: closes(before),
      p1: closes(after),
      p2: { body: "Refs: #9", lastEditedAt: null, closingIssuesReferences: { totalCount: 0, nodes: [] } },
      p3: { body: "", lastEditedAt: after, closingIssuesReferences: { totalCount: 0, nodes: [] } },
      p4: closes(before),
      p5: closes(before, [{ updatedAt: before }, { updatedAt: after }]),
      p6: { body: "Refs: #8", lastEditedAt: null, closingIssuesReferences: { totalCount: 0, nodes: [] } },
    };
  };
  const queries = [];
  const call = async (method, apiPath, body) => {
    assert.equal(`${method} ${apiPath}`, "POST /graphql");
    queries.push(body.query);
    if (body.query.includes("r0: issue(number: 9)")) {
      return { data: { repository: { r0: prefilterIssue(body.query, { updatedAt: after, lastEditedAt: null }), r1: prefilterIssue(body.query, { updatedAt: before, lastEditedAt: null, comments: [{ updatedAt: after }] }) } } };
    }
    return { data: { repository: answers(body.query) } };
  };
  const candidates = [10, 11, 12, 13, 14, 15, 16].map((number, i) => ({ pull: { number }, starts: i === 4 ? [null] : [PASS] }));
  const kept = (await prefilterSpec(call, REPO, candidates)).map((c) => c.pull.number);
  assert.deepEqual(kept, [11, 12, 13, 14, 15, 16]);
  assert.equal(queries.length, 2, "one batched query, plus one for the Refs issues");
  assert.deepEqual(await prefilterSpec(call, REPO, []), []);
});

test("the pre-filter keeps every head whose passes started before the standards trusted list last changed", async () => {
  const pass = "2026-10-19T19:30:00Z";
  const call = async (_method, _apiPath, body) => {
    const issue = prefilterIssue(body.query, { updatedAt: "2026-10-19T19:00:00Z", lastEditedAt: null, repository: { nameWithOwner: REPO } });
    return { data: { repository: { p0: { body: "", lastEditedAt: null, closingIssuesReferences: { totalCount: 1, nodes: [issue] } } } } };
  };
  const kept = async (listAt) => (await prefilterSpec(call, REPO, [{ pull: { number: 10 }, starts: [pass] }], listAt)).map((c) => c.pull.number);
  assert.deepEqual(await kept("2026-10-19T19:45:00Z"), [10], "the list changed after the pass");
  assert.deepEqual(await kept("2026-10-19T19:15:00Z"), [], "the list changed before the pass");
  assert.deepEqual(await kept(""), [], "no commit touches the list");
  assert.deepEqual(await kept(undefined), [], "no standards commit given");
  assert.deepEqual(await kept(null), [10], "the list's change could not be read");
});

test("a pass the standards trusted list changed under re-runs the head's passed checks, read once at STANDARDS_SHA", async () => {
  const standardsSha = "5".repeat(40);
  const listPath = `/repos/melodic-software/standards/commits?path=components/trusted-actors/trusted-actors.json&sha=${standardsSha}&per_page=1`;
  await withTrustedList(async (env) => {
    for (const [changed, reruns] of [
      ["2026-10-19T19:45:00Z", [601]],
      ["2026-10-19T19:15:00Z", []],
    ]) {
      const { setup } = specChanged({ edited: null });
      const reads = [];
      const wrap = setup.github;
      setup.github = (github) =>
        wrap(async (method, apiPath, body) => {
          if (apiPath.startsWith("/repos/melodic-software/standards/")) {
            reads.push(apiPath);
            return listCommits(changed);
          }
          return github(method, apiPath, body);
        });
      const result = await reconcile({ ...setup, env: { ...env, STANDARDS_SHA: standardsSha } });
      assert.equal(result.code, 0);
      assert.deepEqual(result.reruns, reruns, changed);
      assert.deepEqual(reads, [listPath], "one read a run, shared by the pre-filter and the resolver");
    }
  });
});

test("a failed standards list read still re-runs a head whose issue was edited after its pass", async () => {
  await withTrustedList(async (env) => {
    const { setup } = specChanged({ edited: "2026-10-19T19:45:00Z" });
    const wrap = setup.github;
    setup.github = (github) =>
      wrap(async (method, apiPath, body) => {
        if (apiPath.startsWith("/repos/melodic-software/standards/")) {
          throw new Error("HTTP 502");
        }
        return github(method, apiPath, body);
      });
    const result = await reconcile({ ...setup, env: { ...env, STANDARDS_SHA: "5".repeat(40) } });
    assert.equal(result.code, 0);
    assert.deepEqual(result.reruns, [601]);
  });
});

test("the pre-filter keeps a candidate whose issue has more comments than the page read", async () => {
  const before = "2026-10-19T19:00:00Z";
  const page = Array.from({ length: 100 }, () => ({ updatedAt: before }));
  const call = async (_method, _apiPath, body) => {
    const issue = prefilterIssue(body.query, { updatedAt: before, lastEditedAt: null, comments: page, repository: { nameWithOwner: REPO } });
    if (issue.comments) issue.comments = { ...issue.comments, totalCount: 101 };
    return { data: { repository: { p0: { body: "", lastEditedAt: null, closingIssuesReferences: { totalCount: 1, nodes: [issue] } } } } };
  };
  const kept = await prefilterSpec(call, REPO, [{ pull: { number: 10 }, starts: ["2026-10-19T19:30:00Z"] }]);
  assert.deepEqual(kept.map((c) => c.pull.number), [10]);
});

test("an auto-merge PR's spec re-run wins the last place under the cap over another PR's CI set", async () => {
  await withTrustedList(async (env) => {
    const { setup } = specChanged({ edited: "2026-10-19T19:45:00Z", number: 5 });
    const pulls = [pr(2), pr(3), pr(4), pr(5, { autoMerge: { merge_method: "squash" } })];
    const runs = [...setup.runs, run(102, sha(2)), run(103, sha(3), { status: "in_progress", attempt: 2 }), run(104, sha(4), { status: "in_progress", attempt: 2 })];
    const { code, reruns } = await reconcile({ ...setup, pulls, runs, env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, [601]);
  });
});

test("a spec read that fails re-runs nothing and leaves the run green", async (t) => {
  t.mock.method(console, "log", () => {});
  await withTrustedList(async (env) => {
    const { setup } = specChanged({ edited: "2026-10-19T19:45:00Z" });
    const inner = setup.github;
    const failing = (github) => async (method, apiPath, body) => {
      if (apiPath === "/graphql") throw new Error("GraphQL failed with status 502");
      return inner(github)(method, apiPath, body);
    };
    const { code, reruns } = await reconcile({ ...setup, github: failing, env });
    assert.equal(code, 0);
    assert.deepEqual(reruns, []);
  });
});

test("without the trusted list no spec is checked", async () => {
  const { code, reruns } = await reconcile(specChanged({ edited: "2026-10-19T19:45:00Z" }).setup);
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
});

test("act re-runs no CI run whose plan names another record", async (t) => {
  t.mock.method(console, "log", () => {});
  const { github, calls } = fakeGitHub({ pulls: [pr(1)], runs: [run(101, sha(1))] });
  const dir = tempDir("reconcile-");
  try {
    const PLAN_PATH = path.join(dir, "plan.json");
    const item = { kind: "ci", pr: 1, id: 101, path: CHECKS, conclusion: "cancelled", head: sha(1), record: `reconcile-rerun-101-2-${sha(2)}` };
    writeFileSync(PLAN_PATH, JSON.stringify({ items: [item], failed: 0 }));
    const code = await main({ env: { GITHUB_REPOSITORY: REPO, MODE: "act", PLAN_PATH }, github, sleep: async () => {}, now: NOW });
    assert.equal(code, 1);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

const LANE_ID = 9;
const lanePr = (number, opts) => ({ ...pr(number, opts), user: { id: LANE_ID, login: LANE, type: "Bot" } });
const switchJobs = ({ message = `#1: ${KILL_SWITCH_NOTE} (CLAUDE_LANES_DISABLED or CLAUDE_LANES_REPO_DISABLED is not 'false')`, lane = "success" } = {}) => [
  { id: 501, name: "Lint Repo", status: "completed", conclusion: lane, steps: [] },
  { id: 502, name: "ci-status", status: "completed", conclusion: "failure", steps: [], notes: [{ annotation_level: "failure", message }] },
];
async function withLaneList(fn) {
  const dir = tempDir("reconcile-actors-");
  try {
    const actors = path.join(dir, "trusted-actors.json");
    writeFileSync(
      actors,
      JSON.stringify({
        version: 1,
        actors: [
          { id: 100, login: "maintainer", kind: "human" },
          { id: LANE_ID, login: LANE, kind: "bot" },
        ],
      }),
    );
    return await fn({ TRUSTED_ACTORS_PATH: actors, LANE_IDENTITY: LANE });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("a lanes App PR whose ci-status the kill switch failed has it re-run once the switch is off, recorded, past the lookback", async () => {
  await withLaneList(async (env) => {
    for (const created of ["2026-10-19T19:00:00Z", "2026-10-12T19:00:00Z"]) {
      const runs = [failed(101, sha(1), { jobs: switchJobs(), created })];
      const { code, outputs, reruns, failedJobReruns } = await reconcile({ pulls: [lanePr(1)], runs, env });
      assert.equal(code, 0);
      assert.deepEqual(failedJobReruns, [101]);
      assert.deepEqual(reruns, []);
      assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, "", ""]);
    }
  });
});

test("the re-run reads CI Status's kill-switch note, not its alias's", async () => {
  await withLaneList(async (env) => {
    const [lane, gate] = switchJobs();
    const jobs = [lane, { id: 503, name: "ci-status", status: "completed", conclusion: "failure", steps: [], notes: [] }, { ...gate, name: "CI Status" }];
    const { code, failedJobReruns } = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs })], env });
    assert.equal(code, 0);
    assert.deepEqual(failedJobReruns, [101]);
  });
});

test("while the kill switch is on, no lanes App PR is read", async () => {
  await withLaneList(async (env) => {
    const { code, calls } = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs() })], env: { ...env, KILL_SWITCH: "" } });
    assert.equal(code, 0);
    assert.deepEqual(calls, []);
  });
});

test("a ci-status failure with no kill-switch note, another author's PR, a second attempt or no lane identity is not re-run", async () => {
  await withLaneList(async (env) => {
    const cases = [
      { pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs({ message: "#1: the PR body holds it" }) })], env },
      { pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: switchJobs() })], env },
      { pulls: [{ ...lanePr(1), user: { id: LANE_ID, login: LANE, type: "User" } }], runs: [failed(101, sha(1), { jobs: switchJobs() })], env },
      { pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs(), attempt: 2 })], env },
      { pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs() })], env: { TRUSTED_ACTORS_PATH: env.TRUSTED_ACTORS_PATH } },
      { pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs() })] },
    ];
    for (const setup of cases) {
      const { code, calls } = await reconcile(setup);
      assert.equal(code, 0);
      assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
    }
  });
});

test("a kill-switch stop on a newer failed contract-only run is re-run, not hidden by the tested run below it", async () => {
  await withLaneList(async (env) => {
    const contract = [
      { id: 511, name: "Lint Repo", status: "completed", conclusion: "skipped", steps: [] },
      { ...switchJobs()[1], id: 512 },
    ];
    const runs = [run(100, sha(1), { conclusion: "success", created: "2026-10-19T18:00:00Z" }), failed(101, sha(1), { jobs: contract })];
    const { failedJobReruns } = await reconcile({ pulls: [lanePr(1)], runs, env });
    assert.deepEqual(failedJobReruns, [101]);
  });
});

test("a kill-switch stop with a lane that also failed takes the one flake re-run, not a second", async () => {
  await withLaneList(async (env) => {
    const jobs = [...MIXED_JOBS, switchJobs()[1]];
    const { failedJobReruns, outputs } = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs, updated: "2026-10-19T19:59:00Z" })], env });
    assert.deepEqual(failedJobReruns, [101]);
    assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, "", ""]);
  });
});

test("a kill-switch re-run shares the cap of 3, and one re-run since the listing is left alone", async () => {
  await withLaneList(async (env) => {
    const runs = [1, 2, 3, 4].map((n) => failed(100 + n, sha(n), { jobs: switchJobs().map((j) => ({ ...j, id: j.id * 10 + n })) }));
    const capped = await reconcile({ pulls: [1, 2, 3, 4].map((n) => lanePr(n)), runs, env });
    assert.deepEqual(capped.failedJobReruns, [101, 102, 103]);
    const moved = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs() })], env, github: rerunSinceListing(101) });
    assert.deepEqual(moved.failedJobReruns, []);
  });
});

test("ci-status's lanes-hold step still fails a lanes App PR with the kill-switch note the reconciler matches", () => {
  const workflow = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");
  const step = /- name: Fail a lanes App pull request on kill switch, hold path, verifier or veto\n(?:(?:[ ]{8,}.*)?\n)+/.exec(workflow)?.[0] ?? "";
  assert.match(step, /LANES_DISABLED: \$\{\{ vars\.CLAUDE_LANES_DISABLED \}\}/);
  assert.match(step, /const \{ fromRest, switchHold \} = await import\(/);
  const fail = step.split("\n").findIndex((line) => line.includes('echo "::error::${reason//%/%25}"'));
  assert.ok(fail > 0, "the kill-switch error line is in the step");
  assert.match(step.split("\n")[fail + 1], /^[ ]+exit 1$/);
  const lanes = { number: 1, user: { type: "Bot", id: 7 } };
  assert.ok(switchHold(lanes, { appId: "7", disabled: "true", repoDisabled: "false" }).startsWith(`#1: ${KILL_SWITCH_NOTE} (`));
});

const STOP_LINE = (context = "pr-unblock/address-feedback", head = sha(1)) =>
  `'${context}' is failure on ${head}: Lane stopped: feedback-untaken-threads; checked again on a new head. The lane that stopped clears it by running again on this head, or a new head carries none.`;
const stopJobs = ({ notes = [STOP_LINE()] } = {}) => [
  { id: 501, name: "Lint Repo", status: "completed", conclusion: "success", steps: [] },
  {
    id: 502,
    name: "ci-status",
    status: "completed",
    conclusion: "failure",
    steps: [],
    notes: [
      { annotation_level: "notice", message: "github-token=17 not-modified=0 graphql=0" },
      { annotation_level: "failure", message: "Process completed with exit code 1." },
      ...notes.map((message) => ({ annotation_level: "failure", message })),
    ],
  },
];
const BOT = { login: "github-actions[bot]" };
const unblockStatus = (state, { context = "pr-unblock/address-feedback", creator = BOT } = {}) => ({ context, state, creator });
const cleared = (head = sha(1)) => ({ [head]: [unblockStatus("success"), unblockStatus("failure")] });

test("a ci-status that failed on a pr-unblock stop note is not re-run, even once the stop cleared", async () => {
  const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: stopJobs() })], statuses: cleared() });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.ok(!calls.some((c) => c.includes("/statuses")));
});

const SECURITY_REVIEW = ".github/workflows/pr-review-security-hosted.yml";
const NPM_COMPONENTS = "https://status.npmjs.org/api/v2/components.json";
const NEW_NAMES = { model: "Resolve Model", kill: "Check Kill Switch", review: "PR Review" };
const OLD_NAMES = { model: "resolve-model", kill: "kill-switch", review: "pr-review" };
const gatedJobs = ({ stop = "failure", kill = "failure", review = "skipped", names = NEW_NAMES } = {}) => [
  { id: 301, name: names.model, status: "completed", conclusion: "success", steps: [] },
  {
    id: 302,
    name: names.kill,
    status: "completed",
    conclusion: kill,
    steps: [
      { name: "Check the kill switch", status: "completed", conclusion: "success" },
      { name: "Check upstream status", status: "completed", conclusion: "success" },
      { name: "Report the kill switch", status: "completed", conclusion: "skipped" },
      { name: UPSTREAM_STOP_STEP, status: "completed", conclusion: stop },
    ],
  },
  { id: 303, name: `${names.review} / claude-review-status`, status: "completed", conclusion: review, steps: [] },
];
const gated = (id, head, opts = {}, jobs = gatedJobs()) => run(id, head, { path: REVIEW, conclusion: "failure", updated: "2026-10-19T19:00:00Z", jobs, ...opts });

test("the reconciler takes the hosted review lanes among its CI workflows", () => {
  for (const file of [REVIEW, SECURITY_REVIEW]) {
    assert.ok(CI_WORKFLOWS.has(file), file);
  }
});

test("a hosted review run the upstream gate stopped has its failed jobs re-run once, after the plan names its record", async () => {
  for (const path of [REVIEW, SECURITY_REVIEW]) {
    const { failedJobReruns, reruns, code, outputs, planWrites } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1), { path })] });
    assert.equal(code, 0, path);
    assert.equal(planWrites, 0, path);
    assert.deepEqual(failedJobReruns, [201], path);
    assert.deepEqual(reruns, [], path);
    assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, "", ""], path);
  }
});

test("a hosted review run from before the job rename, its gate named kill-switch, is re-run the same way", async () => {
  const { code, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1), {}, gatedJobs({ names: OLD_NAMES }))] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [201]);
});

test("a hosted review run whose gate has its name from before the rename to Check Kill Switch, Kill Switch, is re-run the same way", async () => {
  const { code, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1), {}, gatedJobs({ names: { ...NEW_NAMES, kill: "Kill Switch" } }))] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [201]);
  const other = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1), {}, gatedJobs({ names: { ...NEW_NAMES, kill: "Check Kill" } }))] });
  assert.deepEqual(other.failedJobReruns, [], "a job of another name is no gate");
});

const bothStopped = (n) => [gated(200 + n, sha(n)), gated(300 + n, sha(n), { path: SECURITY_REVIEW })];

test("a PR's two stopped reviews share one place, and a set past the record uploads waits for a later pass", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [...bothStopped(1), ...bothStopped(2), gated(203, sha(3))];
  const { code, outputs, failedJobReruns } = await reconcile({ pulls: [pr(1), pr(2), pr(3)], runs });
  assert.equal(code, 0);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`, `reconcile-rerun-203-2-${sha(3)}`]);
  assert.deepEqual(failedJobReruns, [201, 301, 203]);
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #2: deferred, no record upload left this pass"));
});

test("a set holding three records fills the uploads, so the items after it wait", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [run(101, sha(1)), ...bothStopped(1), gated(202, sha(2)), verifyRun(401)];
  const { code, outputs, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1), pr(2)], runs });
  assert.equal(code, 0);
  assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, `reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`]);
  assert.deepEqual(reruns, [101]);
  assert.deepEqual(failedJobReruns, [201, 301]);
  const lines = log.mock.calls.map((c) => c.arguments[0]);
  assert.ok(lines.includes("reconcile: #2: deferred, no record upload left this pass"));
  assert.ok(lines.includes(`reconcile: lane run 401 (${VERIFY}): deferred, no record upload left this pass`));
});

test("a hosted review run that failed any other way is never re-run", async () => {
  for (const jobs of [
    gatedJobs({ stop: "skipped" }),
    gatedJobs({ review: "failure" }),
    gatedJobs({ kill: "success", stop: "skipped", review: "failure" }),
  ]) {
    const { failedJobReruns, reruns } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1), {}, jobs)] });
    assert.deepEqual([...failedJobReruns, ...reruns], []);
  }
});

test("a hosted review run the upstream gate stopped again at attempt 2 is never re-run", async () => {
  const { failedJobReruns, reruns } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1), { attempt: 2 })] });
  assert.deepEqual([...failedJobReruns, ...reruns], []);
});

test("a lost hosted review run is still reported, not re-run", async () => {
  const { failedJobReruns, reruns } = await reconcile({ pulls: [pr(1)], runs: [run(201, sha(1), { path: SECURITY_REVIEW, conclusion: "timed_out" })] });
  assert.deepEqual([...failedJobReruns, ...reruns], []);
});

test("an upstream-stopped review waits while the gate would still skip it", async () => {
  const npmDown = { components: [{ name: "Package installation", status: "partial_outage", group: false }] };
  const { failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1))], upstream: { ...UPSTREAM_OK, [NPM_COMPONENTS]: npmDown } });
  assert.deepEqual(failedJobReruns, []);
  const slow = { components: [{ name: "Package installation", status: "degraded_performance", group: false }] };
  const { failedJobReruns: ran } = await reconcile({ pulls: [pr(1)], runs: [gated(201, sha(1))], upstream: { ...UPSTREAM_OK, [NPM_COMPONENTS]: slow } });
  assert.deepEqual(ran, [201]);
});

test("the hosted callers still name the stop step as the reconciler reads it", () => {
  for (const file of [REVIEW, SECURITY_REVIEW]) {
    const text = readFileSync(new URL(`../../../${file}`, import.meta.url), "utf8");
    assert.ok(text.includes(`      - name: ${UPSTREAM_STOP_STEP}\n`), file);
  }
});

const NPM_OUTAGE = { components: [{ name: "Package installation", status: "partial_outage", group: false }] };

test("a main-run review is not re-run or recorded while the upstream gate reads an npm outage", async () => {
  const upstream = { ...UPSTREAM_OK, [NPM_COMPONENTS]: NPM_OUTAGE };
  const { reruns, outputs } = await reconcile({ pulls: [], runs: [mainReviewRun(301)], upstream });
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), ["", "", ""]);
});

test("a pr-verify run is recorded and re-run while the upstream gate reads an npm outage", async () => {
  const { reruns, outputs } = await reconcile({ pulls: [], runs: [verifyRun(201)], upstream: { ...UPSTREAM_OK, [NPM_COMPONENTS]: NPM_OUTAGE } });
  assert.deepEqual(reruns, [201]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${MAIN_TIP}`, "", ""]);
});

test("a hosted review re-run in flight takes none of the CI slots and does not hold the PR's CI back", async () => {
  const going = run(202, sha(1), { path: REVIEW, status: "in_progress", attempt: 2 });
  const { reruns } = await reconcile({ pulls: [pr(1)], runs: [going, run(101, sha(1))] });
  assert.deepEqual(reruns, [101]);
});

const stoppedJobs = ({ report = "success", kill = "success", review = "skipped", names = NEW_NAMES } = {}) => [
  { id: 311, name: names.model, status: "completed", conclusion: "success", steps: [] },
  {
    id: 312,
    name: names.kill,
    status: "completed",
    conclusion: kill,
    steps: [
      { name: "Check the kill switch", status: "completed", conclusion: "success" },
      { name: REVIEW_STOP_STEP, status: "completed", conclusion: report },
    ],
  },
  { id: 313, name: names.review, status: "completed", conclusion: review, steps: [] },
];
const stoppedRun = (id, head, opts = {}, jobs = stoppedJobs()) => run(id, head, { path: REVIEW, conclusion: "success", jobs, ...opts });
const redChecks = (id, head, opts = {}) =>
  failed(id, head, {
    jobs: switchJobs({ message: `'pr-review / claude-review-status' did not run on ${head} (https://github.com/o/r/actions/runs/1): ${REVIEW_STOP_NOTE}.` }),
    ...opts,
  });

test("a review run a kill switch stopped is re-run whole once, recorded, at any ci-status attempt and past the lookback", async () => {
  for (const opts of [{}, { attempt: 3 }]) {
    for (const created of ["2026-10-19T19:00:00Z", "2026-10-12T19:00:00Z"]) {
      const runs = [redChecks(101, sha(1), opts), stoppedRun(201, sha(1), { created })];
      const { code, outputs, reruns, failedJobReruns, planWrites } = await reconcile({ pulls: [pr(1)], runs });
      assert.equal(code, 0);
      assert.equal(planWrites, 0);
      assert.deepEqual(reruns, [201]);
      assert.deepEqual(failedJobReruns, []);
      assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, "", ""]);
    }
  }
});

test("a stopped review run from before the job rename is read by its old job names: re-run when skipped, never when it reviewed", async () => {
  const stopped = await reconcile({ pulls: [pr(1)], runs: [redChecks(101, sha(1)), stoppedRun(201, sha(1), {}, stoppedJobs({ names: OLD_NAMES }))] });
  assert.deepEqual(stopped.reruns, [201]);
  const reviewed = await reconcile({ pulls: [pr(1)], runs: [redChecks(101, sha(1)), stoppedRun(201, sha(1), {}, stoppedJobs({ names: OLD_NAMES, review: "success" }))] });
  assert.deepEqual(reviewed.reruns, []);
});

test("both stopped lanes of a head go in one pass; a head whose two records do not fit the uploads left waits", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [1, 2, 3].flatMap((n) => [redChecks(100 + n, sha(n)), stoppedRun(200 + n, sha(n)), stoppedRun(300 + n, sha(n), { path: SECURITY_REVIEW })]);
  const { code, outputs, reruns } = await reconcile({ pulls: [pr(1), pr(2), pr(3)], runs });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201, 301]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`, ""]);
  const said = log.mock.calls.map((c) => String(c.arguments[0]));
  for (const n of [2, 3]) {
    assert.ok(said.includes(`reconcile: #${n}: deferred, no record upload left this pass`), `#${n} waits`);
  }
});

const SWITCHES_OFF = { CLAUDE_REVIEW_DISABLED: "false", CLAUDE_SECURITY_REVIEW_DISABLED: "false" };
const bothLanesStopped = (n) => [redChecks(100 + n, sha(n)), stoppedRun(200 + n, sha(n)), stoppedRun(300 + n, sha(n), { path: SECURITY_REVIEW })];
const windowsLost = (n) => run(400 + n, sha(n), { path: WINDOWS });

test("both lanes a kill switch stopped on one head are re-run whole in one pass, each with its own attempt-2 record and its own place", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [...bothLanesStopped(1), windowsLost(2), windowsLost(3)];
  const { code, reruns, failedJobReruns, outputs } = await reconcile({ pulls: [pr(1), pr(2), pr(3)], runs, env: SWITCHES_OFF });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201, 301, 402], "each lane's whole run, so its attempt 1 stays the stopped one the merge gate reads");
  assert.deepEqual(failedJobReruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`, ""]);
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #3: deferred, all 3 re-run places taken"), "the two lanes took two of the three places");
  assert.equal(outputs.clean, "");
});

test("a stopped lane with no place left is deferred, not skipped, and the pass writes no clean", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [windowsLost(1), windowsLost(2), windowsLost(3), ...bothLanesStopped(4)];
  const full = await reconcile({ pulls: [1, 2, 3, 4].map((n) => pr(n)), runs, env: SWITCHES_OFF });
  assert.deepEqual(full.reruns, [401, 402, 403]);
  assert.deepEqual(records(full.outputs), ["", "", ""]);
  assert.equal(full.outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #4: deferred, all 3 re-run places taken"));
  log.mock.resetCalls();
  const one = await reconcile({ pulls: [1, 2, 4].map((n) => pr(n)), runs: [windowsLost(1), windowsLost(2), ...bothLanesStopped(4)], env: SWITCHES_OFF });
  assert.deepEqual(one.reruns, [401, 402], "a head's two lanes wait together, so their completions cost ci-status one attempt");
  assert.equal(one.outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #4: deferred, only 1 of 3 re-run places left"));
});

test("a stopped lane on a head whose checks run is still going waits for that run, and the pass writes no clean", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const going = run(101, sha(1), { status: "in_progress" });
  const runs = [going, stoppedRun(201, sha(1)), stoppedRun(301, sha(1), { path: SECURITY_REVIEW })];
  const { code, calls, outputs } = await reconcile({ pulls: [pr(1)], runs, env: SWITCHES_OFF });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.equal(outputs.clean, "");
  const said = log.mock.calls.map((c) => String(c.arguments[0]));
  for (const [id, path] of [[201, REVIEW], [301, SECURITY_REVIEW]]) {
    assert.ok(said.includes(`reconcile: #1: review run ${id} (${path}) was stopped by a kill switch; waiting for checks run 101 (${CHECKS}) to finish`), `${id} waits`);
  }
  log.mock.resetCalls();
  const rerunGoing = await reconcile({ pulls: [pr(1)], runs: [run(101, sha(1), { status: "in_progress", attempt: 2 }), stoppedRun(201, sha(1))], env: SWITCHES_OFF });
  assert.deepEqual(rerunGoing.calls.filter((c) => c.startsWith("POST ")), []);
  assert.equal(rerunGoing.outputs.clean, "", "a checks re-run still going holds the stopped lane too");
  assert.ok(log.mock.calls.some((c) => String(c.arguments[0]).includes(`review run 201 (${REVIEW}) was stopped by a kill switch; waiting for checks run 101`)));
  log.mock.resetCalls();
  const reviewed = await reconcile({ pulls: [pr(1)], runs: [going, stoppedRun(201, sha(1), {}, stoppedJobs({ review: "success" }))], env: SWITCHES_OFF });
  assert.equal(reviewed.outputs.clean, "true", "a review that ran leaves nothing to wait for");
  assert.ok(!log.mock.calls.some((c) => String(c.arguments[0]).includes("waiting for checks run")));
});

test("the second stopped lane goes on the next pass, after the first has its re-run", async () => {
  const runs = [redChecks(101, sha(1)), stoppedRun(201, sha(1), { attempt: 2 }), stoppedRun(301, sha(1), { path: SECURITY_REVIEW })];
  const { reruns } = await reconcile({ pulls: [pr(1)], runs });
  assert.deepEqual(reruns, [301]);
});

const RESET_S = NOW / 1000 + 600;
const deferNote = (reset = RESET_S) => [{ annotation_level: "notice", message: `a kill switch stops this review (lanes: kill-switch cause=defer reset=${reset}, CLAUDE_REVIEW_DISABLED: unset)` }];
const deferredJobs = (reset) => stoppedJobs().map((job) => (job.id === 312 ? { ...job, notes: deferNote(reset) } : job));
const deferredRun = (id, head, opts = {}, reset = RESET_S) => stoppedRun(id, head, opts, deferredJobs(reset));
const bothDeferred = (n, reset) => [redChecks(100 + n, sha(n)), deferredRun(200 + n, sha(n), {}, reset), deferredRun(300 + n, sha(n), { path: SECURITY_REVIEW }, reset)];

test("a deferred review waits until RATE_RESET_GRACE_MS past the reset its notice names, then is re-run whole, recorded", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const before = await reconcile({ pulls: [pr(1)], runs: bothDeferred(1), env: SWITCHES_OFF, now: RESET_S * 1000 + 60_000 });
  assert.equal(before.code, 0);
  assert.deepEqual(before.reruns, [], "inside the grace, so the one re-run is not spent in the window that deferred it");
  assert.equal(before.outputs.clean, "", "the next tick runs, not paced");
  assert.ok(log.mock.calls.some((c) => String(c.arguments[0]).startsWith(`reconcile: #1: review run 201 (${REVIEW}) was deferred on the GITHUB_TOKEN budget; waiting for the rate-limit reset at`)));
  assert.ok(before.calls.includes(`GET /repos/${REPO}/check-runs/312/annotations?per_page=100`), "the gate job's notice is read for the reset");
  const after = await reconcile({ pulls: [pr(1)], runs: bothDeferred(1), env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.deepEqual(after.reruns, [201, 301]);
  assert.deepEqual(after.failedJobReruns, []);
  assert.deepEqual(records(after.outputs), [`reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`, ""]);
});

test("deferred reviews take their own band, so they go beside a full set of re-run places", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [windowsLost(1), windowsLost(2), windowsLost(3), ...bothDeferred(4), ...bothDeferred(5)];
  const { code, reruns, outputs } = await reconcile({ pulls: [1, 2, 3, 4, 5].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [401, 402, 403, 204, 304, 205, 305]);
  assert.equal(outputs["record-4"], `reconcile-rerun-305-2-${sha(5)}`, "past the three places' uploads");
  assert.ok(!log.mock.calls.some((c) => String(c.arguments[0]).includes("#4: deferred")));
});

test("the defer band starts at most DEFER_MAX re-runs a pass, a head's two lanes together, and the rest wait with no clean", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const heads = Array.from({ length: DEFER_MAX / 2 + 1 }, (_, i) => i + 1);
  const { code, reruns, outputs } = await reconcile({ pulls: heads.map((n) => pr(n)), runs: heads.flatMap((n) => bothDeferred(n)), env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.equal(reruns.length, DEFER_MAX);
  assert.deepEqual(records(outputs).length, 3);
  assert.equal(outputs[`record-${DEFER_MAX}`], `reconcile-rerun-${300 + DEFER_MAX / 2}-2-${sha(DEFER_MAX / 2)}`);
  assert.equal(outputs[`record-${DEFER_MAX + 1}`], "");
  assert.equal(outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === `reconcile: #${DEFER_MAX / 2 + 1}: its deferred reviews wait, only 0 of ${DEFER_MAX} recovery places left this pass`));
});

const AFTER_GRACE = RESET_S * 1000 + 61_000;
const queued = (n) => [
  { checksRunId: 100 + n, reviewRunId: 200 + n, pr: n, head: sha(n), path: REVIEW },
  { checksRunId: 100 + n, reviewRunId: 300 + n, pr: n, head: sha(n), path: SECURITY_REVIEW },
];
const deferredWaiting = (n, checks = {}) => [run(100 + n, sha(n), { status: "in_progress", ...checks }), deferredRun(200 + n, sha(n)), deferredRun(300 + n, sha(n), { path: SECURITY_REVIEW })];
async function followUpTick(rows, { env = {}, ...opts } = {}) {
  const dir = tempDir("reconcile-followup-");
  const queue = path.join(dir, "followup.json");
  if (rows !== undefined) {
    writeFileSync(queue, JSON.stringify({ run_id: 900, waiting_reviews: rows }));
  }
  try {
    return await reconcile({ now: AFTER_GRACE, ...opts, env: { ...SWITCHES_OFF, FOLLOWUP: "true", FOLLOWUP_PATH: queue, ...env } });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("the full pass queues each stopped review it leaves waiting on a running checks run, and none it can re-run itself", async (t) => {
  t.mock.method(console, "log", () => {});
  const waiting = await reconcile({ pulls: [pr(1)], runs: deferredWaiting(1), carry: null, env: SWITCHES_OFF, now: AFTER_GRACE });
  assert.deepEqual(waiting.reruns, []);
  assert.deepEqual(waiting.settled.waiting_reviews, queued(1));
  assert.deepEqual(waiting.settled, fixture("settled-waiting.json"), "recent-pass.test.mjs reads this writer output as captured; regenerate the fixture from it when the writer changes");
  const done = await reconcile({ pulls: [pr(1)], runs: bothDeferred(1), carry: null, env: SWITCHES_OFF, now: AFTER_GRACE });
  assert.deepEqual(done.reruns, [201, 301], "a finished red checks run lets the pass re-run them");
  assert.deepEqual(done.settled.waiting_reviews, []);
});

test("a 25-review defer backlog re-runs 12 in the full pass and queues the 13 over the cap, which follow-up ticks re-run at most 12 a tick", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const heads = Array.from({ length: 13 }, (_, i) => i + 1);
  const headRuns = (n, attempt = 1) =>
    n === 13 ? [redChecks(113, sha(13)), deferredRun(213, sha(13))] : [redChecks(100 + n, sha(n)), deferredRun(200 + n, sha(n), { attempt }), deferredRun(300 + n, sha(n), { path: SECURITY_REVIEW, attempt })];
  const full = await reconcile({ pulls: heads.map((n) => pr(n)), runs: heads.flatMap((n) => headRuns(n)), carry: null, env: SWITCHES_OFF, now: AFTER_GRACE });
  assert.equal(full.code, 0);
  assert.deepEqual(full.reruns, [201, 301, 202, 302, 203, 303, 204, 304, 205, 305, 206, 306]);
  const overCap = [7, 8, 9, 10, 11, 12].flatMap((n) => queued(n).map((row) => ({ ...row, deferred: true })));
  const queue = [...overCap, { checksRunId: 113, reviewRunId: 213, pr: 13, head: sha(13), path: REVIEW, deferred: true }];
  assert.deepEqual(full.settled.waiting_reviews, queue);
  const first = await followUpTick(queue, { pulls: heads.map((n) => pr(n)), runs: heads.flatMap((n) => headRuns(n, n <= 6 ? 2 : 1)) });
  assert.deepEqual(first.reruns, [207, 307, 208, 308, 209, 309, 210, 310, 211, 311, 212, 312], "the cap of 12 holds on a follow-up tick");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #13: its deferred reviews wait, only 0 of 12 recovery places left this pass"));
  const second = await followUpTick(queue, { pulls: heads.map((n) => pr(n)), runs: heads.flatMap((n) => headRuns(n, n <= 12 ? 2 : 1)) });
  assert.deepEqual(second.reruns, [213], "the next tick takes the one left, the 12 already re-run being past attempt 1");
});

test("a follow-up tick drops a queued over-cap deferral whose head moved on, and re-runs nothing for it", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const rows = queued(1).map((row) => ({ ...row, deferred: true }));
  const moved = await followUpTick(rows, { pulls: [{ ...pr(1), head: { ...pr(1).head, sha: sha(9) } }], runs: bothDeferred(1) });
  assert.deepEqual(moved.reruns, []);
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #1: the pull request is no longer an open ready PR into main at the queued head; the next full pass decides its reviews"));
});

test("an over-cap deferral is accepted on the full pass's gate notes, while a review queued on a running checks run still needs review stops alone", async (t) => {
  t.mock.method(console, "log", () => {});
  const runningLane = () => run(301, sha(1), { path: SECURITY_REVIEW, status: "in_progress", conclusion: null, jobs: [] });
  const notes = [laneNote(STOPPED_LINE), laneNote(LANE_PENDING_LINE), EXIT_LINE];
  const tick = (row) => followUpTick([row], { pulls: [pr(1)], runs: [statusNoted(notes), deferredRun(201, sha(1)), runningLane()] });
  assert.deepEqual((await tick({ ...queued(1)[0], deferred: true })).reruns, [201], "the pending note of the other lane is a gate note the full pass also accepts");
  assert.deepEqual((await tick(queued(1)[0])).reruns, [], "the running-checks queue keeps the narrower acceptance");
});

test("a follow-up tick re-runs the queued reviews whole, recorded, once their checks run finished red on the stop, reading only the queued head", async (t) => {
  t.mock.method(console, "log", () => {});
  const { code, calls, reruns, failedJobReruns, outputs } = await followUpTick(queued(1), { pulls: [pr(1)], runs: bothDeferred(1) });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201, 301]);
  assert.deepEqual(failedJobReruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`, ""]);
  assert.equal(outputs.clean, "", "a follow-up never marks a clean pass, so the pacer reads only full passes");
  const reads = (id) => [`GET /repos/${REPO}/actions/runs/${id}/jobs?filter=latest&per_page=100`, `GET /repos/${REPO}/check-runs/312/annotations?per_page=100`];
  const act = (id) => [`GET /repos/${REPO}/actions/runs/${id}`, `GET /repos/${REPO}/pulls/1`, `POST /repos/${REPO}/actions/runs/${id}/rerun`];
  assert.deepEqual(calls, [
    `GET /repos/${REPO}/actions/runs?head_sha=${sha(1)}&per_page=100`,
    `GET /repos/${REPO}/pulls/1`,
    `GET /repos/${REPO}/actions/runs/101/jobs?filter=latest&per_page=100`,
    `GET /repos/${REPO}/check-runs/502/annotations?per_page=100`,
    ...reads(201),
    ...reads(301),
    ...act(201),
    ...act(301),
  ]);
});

test("a queued review already re-run (attempt 2) is skipped, so a later tick never doubles a re-run", async (t) => {
  t.mock.method(console, "log", () => {});
  const both = [redChecks(101, sha(1)), deferredRun(201, sha(1), { attempt: 2 }), deferredRun(301, sha(1), { path: SECURITY_REVIEW, attempt: 2 })];
  const again = await followUpTick(queued(1), { pulls: [pr(1)], runs: both });
  assert.equal(again.code, 0);
  assert.deepEqual(again.calls.filter((c) => c.startsWith("POST ")), []);
  const one = [redChecks(101, sha(1)), deferredRun(201, sha(1), { attempt: 2 }), deferredRun(301, sha(1), { path: SECURITY_REVIEW })];
  assert.deepEqual((await followUpTick(queued(1), { pulls: [pr(1)], runs: one })).reruns, [301], "the lane still at attempt 1 goes");
});

test("a follow-up tick leaves a queued review alone while its checks run is still going, before its reset's grace, or when a kill switch stop needs a place", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const said = () => log.mock.calls.map((c) => String(c.arguments[0]));
  const going = await followUpTick(queued(1), { pulls: [pr(1)], runs: deferredWaiting(1) });
  assert.deepEqual(going.reruns, []);
  assert.ok(said().includes("reconcile: #1: checks run 101 has not finished; the next tick looks again"));
  log.mock.resetCalls();
  const early = await followUpTick(queued(1), { pulls: [pr(1)], runs: bothDeferred(1), now: RESET_S * 1000 + 60_000 });
  assert.deepEqual(early.reruns, []);
  assert.ok(said().some((line) => line.startsWith(`reconcile: #1: review run 201 (${REVIEW}) was deferred on the GITHUB_TOKEN budget; waiting for the rate-limit reset at`)));
  log.mock.resetCalls();
  const stopped = await followUpTick(queued(1), { pulls: [pr(1)], runs: bothLanesStopped(1) });
  assert.deepEqual(stopped.reruns, []);
  assert.ok(said().includes("reconcile: #1: its stopped reviews are not all queued deferrals, and a full pass counts the re-run places; the next full pass decides its reviews"));
});

test("a follow-up tick leaves the head to the full pass when its queued checks run is superseded, its PR left main, a CI run needs recovery first, or a stopped sibling is not a queued deferral", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const posts = (result) => result.calls.filter((c) => c.startsWith("POST "));
  const newer = redChecks(150, sha(1), { created: "2026-10-19T19:10:00Z" });
  const superseded = await followUpTick(queued(1), { pulls: [pr(1)], runs: [...deferredWaiting(1), newer] });
  assert.deepEqual(posts(superseded), [], "a newer red checks run on the same head while the queued one still runs");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: #1: checks run 101 is no longer the head's newest; the next full pass decides its reviews"));
  const retargeted = { ...pr(1), base: { ref: "release" } };
  const offMain = await followUpTick(queued(1), { pulls: [retargeted], runs: bothDeferred(1) });
  assert.deepEqual(posts(offMain), [], "a pull request retargeted off main");
  for (const live of [{ ...pr(1), draft: true }, { ...pr(1), state: "closed" }, { ...pr(1), head: { ...pr(1).head, sha: sha(9) } }]) {
    assert.deepEqual(posts(await followUpTick(queued(1), { pulls: [live], runs: bothDeferred(1) })), [], JSON.stringify(live));
  }
  const recovery = await followUpTick(queued(1), { pulls: [pr(1)], runs: [...bothDeferred(1), windowsLost(1)] });
  assert.deepEqual(posts(recovery), [], "a cancelled CI run on the head is the full pass's to re-run first");
  const flaky = await followUpTick(queued(1), { pulls: [pr(1)], runs: [...bothDeferred(1), failed(401, sha(1), { path: WINDOWS, jobs: MIXED_JOBS })] });
  assert.deepEqual(posts(flaky), [], "a failed first attempt of another CI run is the full pass's flake re-run first");
  const ownJobs = stoppedJobs().map((job) => ({ ...job, id: job.id + 1000 }));
  const mixed = [redChecks(101, sha(1)), deferredRun(201, sha(1)), stoppedRun(301, sha(1), { path: SECURITY_REVIEW }, ownJobs)];
  assert.deepEqual(posts(await followUpTick(queued(1), { pulls: [pr(1)], runs: mixed })), [], "one deferred and one kill-switch sibling go together in a full pass");
  const unqueued = await followUpTick(queued(1).slice(0, 1), { pulls: [pr(1)], runs: bothDeferred(1) });
  assert.deepEqual(posts(unqueued), [], "a stopped sibling the queue does not name");
  assert.deepEqual((await followUpTick(queued(1), { pulls: [pr(1)], runs: bothDeferred(1) })).reruns, [201, 301], "the same head with none of these goes");
});

const laneUrl = (id) => `https://github.com/${REPO}/actions/runs/${id}`;
const REVIEW_CHECK = "PR Review / Status";
const SECURITY_CHECK = "PR Review Security / Status";
const STOPPED_LINE = `'${REVIEW_CHECK}' did not run on ${sha(1)} (${laneUrl(201)}): an API budget defer or a kill switch was on when it started. Once it is off, the lost-run reconciler re-runs it, or a person on the trusted-actor list re-runs all jobs of ${laneUrl(201)}; ci-status re-runs when it finishes.`;
const UPSTREAM_LINE = `'${SECURITY_CHECK}' did not run on ${sha(1)} (${laneUrl(301)}): GitHub Actions or npm listed an outage on its status page when it started. Within 24 hours of the run, the lost-run reconciler re-runs its failed jobs once, as soon as neither lists an outage and GitHub Actions is operational. Once that review passes, its dispatch re-runs this ci-status job under the reconciler's record, so pr-verify accepts it; if that re-run does not come, a person re-runs this ci-status job, not the review run; after 24 hours, push to the head.`;
const LANE_PENDING_LINE = `'${SECURITY_CHECK}' has not finished on ${sha(1)} (${laneUrl(301)}). ci-status waited 0s for it; pr-dispatch-feedback re-runs ci-status a few minutes after the review finishes, so no manual re-run is needed.`;
const LANE_MISSING_LINE = `'${SECURITY_CHECK}' is missing: no pr-review-security-hosted.yml run on ${sha(1)} yet. ci-status does not wait for a lane with no run; pr-dispatch-feedback re-runs ci-status a few minutes after the review finishes, so no manual re-run is needed.`;
const FLOOR_LINE = `'gh api repos/${REPO}/pulls/1/files?per_page=100 --paginate' was not sent: GitHub's core API rate limit holds until 2026-10-19T19:00:00Z`;
const FLOOR_COMPANION_LINE = "could not read the files of #1; re-run this run.";
const HOLD_CONFIG_LINE = "could not read docs/conventions/pr-pipeline.yaml in the hold config (the default branch's tip at run time, or the base commit for another base); re-run this run.";
const laneNote = (message) => ({ annotation_level: "failure", title: "", message });
const EXIT_LINE = laneNote("Process completed with exit code 1.");
const statusNoted = (notes) =>
  failed(101, sha(1), {
    jobs: [
      { id: 501, name: "Lint Repo", status: "completed", conclusion: "success", steps: [] },
      { id: 502, name: "ci-status", status: "completed", conclusion: "failure", steps: [], notes },
    ],
  });
const otherLaneFailed = () => run(301, sha(1), { path: SECURITY_REVIEW, conclusion: "failure", jobs: [] });
const HELD_SHA = "40b01591554b44f26576ccf3ce96fc56ebde5537";
const heldLaneUrl = (id) => `https://github.com/melodic-software/claude-code-plugins/actions/runs/${id}`;
const HELD_STOP_LINES = [
  `'PR Review Security / Status' did not run on ${HELD_SHA} (${heldLaneUrl(45476481081)}): an API budget defer or a kill switch was on when it started. Once it is off, the lost-run reconciler re-runs it, or a person on the trusted-actor list re-runs all jobs of ${heldLaneUrl(45476481081)}; ci-status re-runs when it finishes.`,
  `'PR Review / Status' did not run on ${HELD_SHA} (${heldLaneUrl(45476481346)}): an API budget defer or a kill switch was on when it started. Once it is off, the lost-run reconciler re-runs it, or a person on the trusted-actor list re-runs all jobs of ${heldLaneUrl(45476481346)}; ci-status re-runs when it finishes.`,
];
const NEEDS_HUMAN_LINE =
  "#18878 carries 'needs-human' (**claude-security-review** holds this pull request for a person (critical-security) at `b5c987c9c37f89d578c50815a99654094e0e9d88`. CRITICAL command injection in plugins/guardrails/hooks/block-body-format-violation.sh:365. A quoted issue-kind key in a checkout's tracked docs/conventions/source-contro). Removing the label approves this pull request; ci-status re-runs on the unlabel.";
const DO_NOT_MERGE_LINE = "check-contract: this PR carries the 'do-not-merge' label; remove it to merge.";
const CONTRACT_FAILED_LINE = "ci-status: the pull-request contract or the draft policy failed; see the step above.";
const heldStatusNotes = () => [
  { annotation_level: "notice", title: "api-routes", message: "github-token repos/{repo}/actions/runs/{n}/jobs=2 repos/{repo}/actions/runs=1 repos/{repo}/issues/{n}/comments=1 repos/{repo}/issues/{n}/events=1 repos/{repo}/issues/{n}/labels=1 repos/{repo}/pulls/{n}=1 repos/{repo}/pulls/{n}/files=1 rest=0" },
  { annotation_level: "notice", title: "api-calls", message: "github-token=8 not-modified=0 graphql=0 core-by-reset=1795551730:1,1795554280:3 core-unread=4" },
  EXIT_LINE,
  ...HELD_STOP_LINES.map(laneNote),
  { annotation_level: "notice", title: "api-calls", message: "github-token=5 not-modified=0 graphql=1" },
  EXIT_LINE,
  laneNote(NEEDS_HUMAN_LINE),
];

test("a follow-up tick re-runs a deferred review only when every ci-status failure is a review stop, past GitHub's exit-code note", async (t) => {
  t.mock.method(console, "log", () => {});
  const tick = (notes) => followUpTick(queued(1).slice(0, 1), { pulls: [pr(1)], runs: [statusNoted(notes), deferredRun(201, sha(1)), otherLaneFailed()] });
  assert.deepEqual((await tick([laneNote(STOPPED_LINE), laneNote(UPSTREAM_LINE), EXIT_LINE])).reruns, [], "an outage note for the other lane leaves the head to the full pass");
  assert.deepEqual((await tick([laneNote(STOPPED_LINE), EXIT_LINE])).reruns, [201], "the review stop alone, beside the exit-code note, re-runs the deferred review");
});

test("the full pass re-runs a head's stopped reviews only when every other ci-status failure is a gate note, past GitHub's exit-code note", async (t) => {
  t.mock.method(console, "log", () => {});
  const runningLane = () => run(301, sha(1), { path: SECURITY_REVIEW, status: "in_progress", conclusion: null, jobs: [] });
  const stop = laneNote(STOPPED_LINE);
  const switchLine = (pull) => laneNote(switchHold(pull, { appId: String(LANE_ID), disabled: "true", repoDisabled: "false" }));
  const floor = [laneNote(FLOOR_COMPANION_LINE), laneNote(FLOOR_LINE)];
  const PUSH_HISTORY_CALL = "repos/REPO/activity?ref=refs%2Fheads%2Ffeat%2Ffloor-tie&direction=desc&per_page=100 -i";
  const floorCall = (call) => `'gh api ${call.replace("REPO", REPO)}' was not sent: GitHub's core API rate limit holds until 2026-10-19T19:00:00Z`;
  const cases = [
    ["an outage note for the other lane is a real failure, so no stopped review is re-run", [stop, laneNote(UPSTREAM_LINE), EXIT_LINE], []],
    ["the review stop alone, beside the exit-code note, re-runs the deferred review", [stop, EXIT_LINE], [201]],
    ["the real failure alone re-runs nothing", [laneNote(UPSTREAM_LINE), EXIT_LINE], []],
    ["a lanes App PR's kill-switch note beside the review stop is a gate: the stopped review re-runs, and ci-status waits for it", [switchLine(lanePr(1)), stop, EXIT_LINE], [201], lanePr(1)],
    ["a rate-limit floor note and its companion beside the review stop are gates, so the stopped review still re-runs", [...floor, stop, EXIT_LINE], [201]],
    ["a local 'could not read' failure beside a floor note is a real failure, so no stopped review is re-run", [laneNote(HOLD_CONFIG_LINE), ...floor, stop, EXIT_LINE], []],
    ...[
      ["the jobs of run 301", "repos/REPO/actions/runs/301/jobs?filter=latest&per_page=100"],
      ["run 301", "repos/REPO/actions/runs/301"],
      ["the annotations of job 9001", "repos/REPO/check-runs/9001/annotations?per_page=100"],
      [`the pull_request runs on ${sha(1)}`, `repos/REPO/actions/runs?head_sha=${sha(1)}&event=pull_request&per_page=100`],
      [`the pr-review-security-hosted.yml runs on ${sha(1)}`, `repos/REPO/actions/workflows/pr-review-security-hosted.yml/runs?head_sha=${sha(1)}&event=pull_request&per_page=100`],
      ["#1", "repos/REPO/pulls/1"],
      ["the reviews of #1", "repos/REPO/pulls/1/reviews?per_page=100 --paginate"],
      ["the comments of #1", "repos/REPO/issues/1/comments?per_page=100 --paginate"],
      ["the push history of feat/floor-tie", PUSH_HISTORY_CALL],
    ].map(([what, call]) => [
      `read_api's 'could not read ${what}' beside the floor note for its call is a gate, so the stopped review still re-runs`,
      [laneNote(`could not read ${what}; re-run this run.`), laneNote(floorCall(call)), stop, EXIT_LINE],
      [201],
    ]),
    ["a 'could not read' naming another run than the floor note's call is a real failure", [laneNote("could not read the jobs of run 302; re-run this run."), laneNote(floorCall("repos/REPO/actions/runs/301/jobs?filter=latest&per_page=100")), stop, EXIT_LINE], []],
    ["a push history naming another branch than the floor note's call is a real failure", [laneNote("could not read the push history of feat/floor; re-run this run."), laneNote(floorCall(PUSH_HISTORY_CALL)), stop, EXIT_LINE], []],
    ["the other lane still running beside the review stop re-runs the stopped review", [stop, laneNote(LANE_PENDING_LINE), EXIT_LINE], [201], pr(1), runningLane()],
    ["the other lane with no run yet beside the review stop re-runs the stopped review", [stop, laneNote(LANE_MISSING_LINE), EXIT_LINE], [201], pr(1), null],
    ["a needs-human hold beside the review stop keeps ci-status red by itself, so the stopped review re-runs", [stop, EXIT_LINE, laneNote(NEEDS_HUMAN_LINE), EXIT_LINE], [201]],
    ["a needs-human hold beside the review stop and an outage note re-runs nothing", [stop, laneNote(UPSTREAM_LINE), EXIT_LINE, laneNote(NEEDS_HUMAN_LINE), EXIT_LINE], []],
  ];
  await withLaneList(async (lanes) => {
    for (const [name, notes, reruns, pull = pr(1), other = otherLaneFailed()] of cases) {
      await t.test(name, async () => {
        const runs = [statusNoted(notes), deferredRun(201, sha(1)), ...(other ? [other] : [])];
        const result = await reconcile({ pulls: [pull], runs, carry: null, env: { ...SWITCHES_OFF, ...lanes }, now: AFTER_GRACE });
        assert.deepEqual({ reruns: result.reruns, failedJobReruns: result.failedJobReruns }, { reruns, failedJobReruns: [] });
      });
    }
  });
});

test("the gate-note rule needs a review stop: a kill-switch, floor, pending or missing note alone is not one", () => {
  const notes = (...messages) => [...messages.map(laneNote), EXIT_LINE];
  assert.equal(reviewStopsAmidGateNotes(notes(switchHold(lanePr(1), { appId: String(LANE_ID), disabled: "true", repoDisabled: "false" }))), false, "a kill-switch note alone");
  assert.equal(reviewStopsAmidGateNotes(notes(FLOOR_COMPANION_LINE, FLOOR_LINE)), false, "a floor note and its companion alone");
  assert.equal(reviewStopsAmidGateNotes(notes(LANE_PENDING_LINE)), false, "a pending review alone");
  assert.equal(reviewStopsAmidGateNotes(notes(LANE_MISSING_LINE)), false, "a missing review alone");
  assert.equal(reviewStopsAmidGateNotes(notes(STOPPED_LINE, FLOOR_COMPANION_LINE, FLOOR_LINE)), true, "the same floor notes beside a review stop");
  assert.equal(reviewStopsAmidGateNotes(notes(STOPPED_LINE, FLOOR_COMPANION_LINE)), false, "a 'could not' error with no floor note to name its call");
});

test("a label hold beside a review stop is neutral: the stopped review re-runs, and a hold alone or an unrelated failure beside it re-runs nothing", () => {
  assert.equal(reviewStopsAmidGateNotes(heldStatusNotes()), true, "ci-status run 45476480140's real notes: two review stops and a needs-human hold");
  assert.equal(reviewStopsAmidGateNotes([laneNote(NEEDS_HUMAN_LINE), EXIT_LINE]), false, "a needs-human hold alone");
  assert.equal(reviewStopsAmidGateNotes([...heldStatusNotes(), laneNote(UPSTREAM_LINE)]), false, "an outage note beside the hold and the stops");
  assert.equal(reviewStopsAmidGateNotes([...heldStatusNotes(), laneNote("Error: 3 tests failed.")]), false, "an unknown failure beside the hold and the stops");
  const stops = HELD_STOP_LINES.map(laneNote);
  assert.equal(reviewStopsAmidGateNotes([...stops, laneNote(CONTRACT_FAILED_LINE), laneNote(DO_NOT_MERGE_LINE), EXIT_LINE]), true, "a do-not-merge hold and its contract companion beside the stops");
  assert.equal(reviewStopsAmidGateNotes([laneNote(CONTRACT_FAILED_LINE), laneNote(DO_NOT_MERGE_LINE), EXIT_LINE]), false, "a do-not-merge hold alone");
  assert.equal(reviewStopsAmidGateNotes([...stops, laneNote(CONTRACT_FAILED_LINE), EXIT_LINE]), false, "a contract failure with no label hold beside the stops");
  assert.equal(reviewStopsAmidGateNotes([...stops, laneNote(NEEDS_HUMAN_LINE.replace("Removing the label", "Removing it")), EXIT_LINE]), false, "a hold note of another shape");
});

const VERIFY_MISSING_LINE = `#1: pr-verify has no verdict on ${sha(1)} yet; pr-verify judges this head when this run ends, and its verdict re-runs ci-status.`;
const VERIFY_FAILED_LINE = `#1: pr-verify's status on ${sha(1)} is failure; a pass at a new head, a re-judgment after a trusted person edits the body, or an approving review of this head by a person on the trusted-actor list lifts it, and ci-status re-runs then.`;

const CI_STATUS_FLOOR = fixture("annotations-floor.json")["ci-status-133584509558"];
const capturedNote = (message) => ({ ...CI_STATUS_FLOOR.find((note) => note.annotation_level === "failure"), message });
const CAPTURED_EXIT = capturedNote("Process completed with exit code 1.");

test("a verify-hold line is a companion to a review stop, a pending review and a floor note, never a cause alone", () => {
  const verify = [capturedNote(VERIFY_FAILED_LINE), CAPTURED_EXIT];
  assert.equal(reviewStopsAmidGateNotes([capturedNote(STOPPED_LINE), CAPTURED_EXIT, ...verify]), true, "a review stop beside the verify hold");
  assert.equal(reviewStopsAmidGateNotes(verify), false, "the verify hold alone");
  assert.equal(pendingReviewNoted([capturedNote(LANE_PENDING_LINE), CAPTURED_EXIT, capturedNote(VERIFY_MISSING_LINE), CAPTURED_EXIT]), true, "a pending review beside the verify hold");
  assert.equal(pendingReviewNoted([capturedNote(LANE_PENDING_LINE), CAPTURED_EXIT, CAPTURED_EXIT]), false, "a second exit with no verify hold");
  assert.equal(pendingReviewNoted([capturedNote(LANE_PENDING_LINE), CAPTURED_EXIT, capturedNote(VERIFY_MISSING_LINE), capturedNote(VERIFY_FAILED_LINE), CAPTURED_EXIT, CAPTURED_EXIT]), false, "two verify-hold lines");
  assert.equal(pendingReviewNoted(verify), false, "the verify hold alone");
  assert.equal(floorNoted(CI_STATUS_FLOOR), true, "the captured ci-status floor notes");
  assert.equal(floorNoted([...CI_STATUS_FLOOR, ...verify]), true, "a floor note beside the verify hold");
  assert.equal(floorNoted(verify), false, "the verify hold alone");
  assert.equal(onlyReviewStopsNoted([capturedNote(STOPPED_LINE), CAPTURED_EXIT, capturedNote(VERIFY_MISSING_LINE), CAPTURED_EXIT]), true, "a follow-up review stop beside the verify hold");
  assert.equal(onlyReviewStopsNoted([capturedNote(STOPPED_LINE), CAPTURED_EXIT]), true, "a follow-up review stop alone");
  assert.equal(onlyReviewStopsNoted([capturedNote(STOPPED_LINE), capturedNote(VERIFY_MISSING_LINE), capturedNote(VERIFY_FAILED_LINE), CAPTURED_EXIT]), false, "a follow-up review stop beside two verify-hold lines");
  assert.equal(onlyReviewStopsNoted([capturedNote(STOPPED_LINE), capturedNote(LANE_PENDING_LINE), CAPTURED_EXIT]), false, "a follow-up review stop beside a pending review, which the full pass counts places for");
  assert.equal(onlyReviewStopsNoted(verify), false, "the verify hold alone, on a follow-up");
  assert.equal(floorNoted([...CI_STATUS_FLOOR, capturedNote(VERIFY_FAILED_LINE.replace("failure", "success")), CAPTURED_EXIT]), false, "a success state is no verify-hold line");
});

test("a follow-up tick names itself in a notice with its queued and planned counts", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const notices = () => log.mock.calls.map((c) => String(c.arguments[0])).filter((line) => line.startsWith("::notice title=reconcile::reconcile follow-up tick: "));
  await followUpTick(queued(1), { pulls: [pr(1)], runs: bothDeferred(1) });
  assert.deepEqual(notices(), ["::notice title=reconcile::reconcile follow-up tick: 2 queued, 2 re-run"]);
  log.mock.resetCalls();
  await followUpTick(queued(1), { pulls: [pr(1)], runs: deferredWaiting(1) });
  assert.deepEqual(notices(), ["::notice title=reconcile::reconcile follow-up tick: 2 queued, 0 re-run"]);
});

test("a follow-up tick with no readable queue reads and re-runs nothing", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  for (const rows of [undefined, [{ ...queued(1)[0], head: "not a sha" }]]) {
    const { code, calls } = await followUpTick(rows, { pulls: [pr(1)], runs: bothDeferred(1) });
    assert.equal(code, 0);
    assert.deepEqual(calls, []);
  }
  assert.ok(log.mock.calls.some((c) => String(c.arguments[0]).startsWith("reconcile: no follow-up queue was read (")));
});

const deferredVerify = (id, reset = RESET_S) => ({
  ...verifyRun(id, { conclusion: "success", created: "2026-10-19T19:40:00Z" }),
  jobs: [
    {
      id: 7001,
      name: "Check Intent",
      status: "completed",
      conclusion: "success",
      steps: [
        { name: "Set up job", status: "completed", conclusion: "success" },
        { name: "Resolve the pull request", status: "completed", conclusion: "success" },
        { name: "Note the hold", status: "completed", conclusion: "skipped" },
        { name: "Check the trigger", status: "completed", conclusion: "success" },
        { name: "Check the token budget", status: "completed", conclusion: "success" },
        { name: DEFER_STEP, status: "completed", conclusion: "success" },
        { name: "Assert the gate and the resolver agree", status: "completed", conclusion: "skipped" },
        { name: "Complete job", status: "completed", conclusion: "success" },
      ],
      notes: [{ annotation_level: "notice", title: "pr-verify", message: `deferred: the GITHUB_TOKEN window is projected to run short (cause=defer reset=${reset})` }],
    },
  ],
});
const JUDGED_DONE = "2026-10-19T19:49:00Z";
const judgedChecks = (n) => run(500 + n, sha(n), { conclusion: "success", updated: JUDGED_DONE });
const judgedVerify = (id) => ({ ...deferredVerify(id), created_at: "2026-10-19T19:50:00Z" });
const judgedHeads = (count) => Array.from({ length: count }, (_, i) => 20 + i);

test("a deferred verify run waits until RATE_RESET_GRACE_MS past the reset its notice names, then is re-run once, recorded", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const before = await reconcile({ pulls: [], runs: [deferredVerify(371)], carry: null, now: RESET_S * 1000 + 60_000 });
  assert.equal(before.code, 0);
  assert.deepEqual(before.reruns, [], "inside the grace, so the one re-run is not spent in the window that deferred it");
  assert.equal(before.outputs.clean, "", "the next tick runs, not paced");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === "reconcile: lane run 371 (.github/workflows/pr-verify.yml) was deferred on the GITHUB_TOKEN budget; waiting for the rate-limit reset at 2026-10-19T20:10:00.000Z"));
  assert.deepEqual([before.settled.jobs[0].deferred, before.settled.jobs[0].reset], [true, Date.parse("2026-10-19T20:10:00Z")], "the deferral and its reset are carried");
  const after = await reconcile({ pulls: [], runs: [deferredVerify(371)], carry: null, now: RESET_S * 1000 + 61_000 });
  assert.deepEqual(after.reruns, [371]);
  assert.deepEqual(records(after.outputs), [`reconcile-rerun-371-2-${MAIN_TIP}`, "", ""]);
  const carried = await reconcile({ pulls: [], runs: [deferredVerify(371)], carry: JSON.stringify(before.settled), now: RESET_S * 1000 + 61_000 });
  assert.deepEqual(heldReads(carried.calls, 371), [], "a carried deferral is not read again");
  assert.deepEqual(carried.reruns, [371]);
});

const recordNote = (stop) => ({ annotation_level: "notice", title: "stop-record", message: stopRecordLine(stop).slice("::notice title=stop-record::".length) });
const NOTE_FORMS = {
  record: (reset) => [recordNote({ pool: "core", cause: "defer", reset })],
  both: (reset) => [recordNote({ pool: "core", cause: "defer", reset }), ...deferNote(reset)],
};
const verifyNoted = (id, notes) => {
  const deferred = deferredVerify(id);
  deferred.jobs[0].notes = notes;
  return deferred;
};
const reviewsNoted = (n, notes) => [redChecks(100 + n, sha(n)), ...[{}, { path: SECURITY_REVIEW }].map((opts, i) => stoppedRun((2 + i) * 100 + n, sha(n), opts, stoppedJobs().map((job) => (job.id === 312 ? { ...job, notes } : job))))];

test("a stop record decides a deferral as the older notice text does, alone or beside it, with the same reads", async (t) => {
  t.mock.method(console, "log", () => {});
  const pass = async (notes, now) => {
    const { code, reruns, calls, outputs } = await reconcile({ pulls: [pr(1)], runs: [...reviewsNoted(1, notes), verifyNoted(371, notes.map((note) => (note.title === "stop-record" ? note : { ...note, title: "pr-verify" })))], env: SWITCHES_OFF, carry: null, now });
    return { code, reruns, calls, outputs };
  };
  for (const now of [RESET_S * 1000 + 60_000, RESET_S * 1000 + 61_000]) {
    const text = await pass(deferNote(RESET_S), now);
    for (const [form, notes] of Object.entries(NOTE_FORMS)) {
      assert.deepEqual(await pass(notes(RESET_S), now), text, `${form} at ${now - RESET_S * 1000} ms past the reset`);
    }
  }
  assert.deepEqual((await pass(deferNote(RESET_S), RESET_S * 1000 + 60_000)).reruns, [], "the pin holds a wait inside the grace");
  assert.deepEqual((await pass(deferNote(RESET_S), RESET_S * 1000 + 61_000)).reruns.sort(), [201, 301, 371], "and a re-run past it");
});

test("a switch stop's record names no deferral, so the stopped review re-runs now as an unnoted stop does", async () => {
  const unnoted = await reconcile({ pulls: [pr(1)], runs: reviewsNoted(1, [{ annotation_level: "notice", message: "api calls: 12" }]), env: SWITCHES_OFF });
  const switched = await reconcile({ pulls: [pr(1)], runs: reviewsNoted(1, [recordNote({ cause: "switch" })]), env: SWITCHES_OFF });
  assert.deepEqual(switched.reruns, unnoted.reruns);
  assert.deepEqual(switched.reruns, [201, 301]);
});

test("a deferred verify run whose notice names no reset is read again next pass, not re-run", async () => {
  const unnoted = deferredVerify(372);
  unnoted.jobs[0].notes = [{ annotation_level: "notice", message: "api calls: 12" }];
  const { code, reruns, settled } = await reconcile({ pulls: [], runs: [unnoted], carry: null, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
  assert.deepEqual(settled.runs, [], "not settled, so the next pass reads it");
});

test("a deferred verify run takes the defer band, so it goes beside a full set of re-run places", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const [judged] = judgedHeads(1);
  const runs = [windowsLost(1), windowsLost(2), windowsLost(3), judgedChecks(judged), judgedVerify(371)];
  const { code, reruns, outputs } = await reconcile({ pulls: [1, 2, 3, judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [371, 401, 402, 403], "the deferred verify run is placed before the re-run places");
  assert.ok(Object.values(outputs).includes(`reconcile-rerun-371-2-${MAIN_TIP}`), "its record is named");
  assert.ok(!log.mock.calls.some((c) => String(c.arguments[0]).includes("lane run 371 (.github/workflows/pr-verify.yml): deferred")));
});

test("a deferred verify run that pairs with no open pull request's checks run is not placed first and keeps its old place after the re-run places", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const runs = [windowsLost(1), windowsLost(2), windowsLost(3), deferredVerify(371)];
  const { code, reruns, outputs } = await reconcile({ pulls: [1, 2, 3].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [401, 402, 403, 371], "no open head's checks run completed near it, so it judges no known head and follows the re-run places");
  assert.ok(Object.values(outputs).includes(`reconcile-rerun-371-2-${MAIN_TIP}`), "it is still re-run, with its record named");
  assert.ok(
    log.mock.calls.some((c) => c.arguments[0] === "reconcile: lane run 371 (.github/workflows/pr-verify.yml): deferred, but no open pull request's checks run completed near it, so it keeps its place after the review re-runs"),
    "the pass says why it is not placed first",
  );
});

test("a deferred verify run that pairs nearest a head with no waiting reviews is not placed first while another head in its window has deferred reviews waiting", async (t) => {
  t.mock.method(console, "log", () => {});
  const [judged] = judgedHeads(1);
  const near = run(500 + judged, sha(judged), { conclusion: "success", updated: "2026-10-19T19:30:40Z" });
  const verify = { ...deferredVerify(371), created_at: "2026-10-19T19:30:45Z" };
  const { code, reruns } = await reconcile({ pulls: [1, judged].map((n) => pr(n)), runs: [...bothDeferred(1), near, verify], env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201, 301, 371], "#1's checks finished 45 s before the run and the other head's 5 s before, so either head could own it and #1's reviews go first");
});

test("a deferred verify run pairs by the time its head's checks started it, not by a later checks run on that head", async (t) => {
  t.mock.method(console, "log", () => {});
  const [judged] = judgedHeads(1);
  const later = run(600 + judged, sha(judged), { conclusion: "cancelled", created: "2026-10-19T20:05:00Z", updated: "2026-10-19T20:10:00Z" });
  const runs = [windowsLost(1), judgedChecks(judged), later, judgedVerify(371)];
  const { code, reruns } = await reconcile({ pulls: [1, judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.equal(reruns[0], 371, "a cancelled checks run 20 min later does not move the time the verify run is paired from");
});

test("a deferred verify run shares DEFER_MAX with deferred reviews and takes its place first, so the last review head waits with no clean", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const heads = Array.from({ length: DEFER_MAX / 2 }, (_, i) => i + 1);
  const [judged] = judgedHeads(1);
  const runs = [...heads.flatMap((n) => bothDeferred(n)), judgedChecks(judged), judgedVerify(371)];
  const { code, reruns, outputs } = await reconcile({ pulls: [...heads, judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.equal(reruns.length, DEFER_MAX - 1, "the verify run and five heads' two reviews");
  assert.equal(reruns[0], 371);
  assert.ok(!reruns.includes(200 + DEFER_MAX / 2) && !reruns.includes(300 + DEFER_MAX / 2), "the last head's reviews wait together");
  assert.equal(outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => c.arguments[0] === `reconcile: #${DEFER_MAX / 2}: its deferred reviews wait, only 1 of ${DEFER_MAX} recovery places left this pass`));
});

test("a deferred verify run is recovered even when more deferred reviews wait than DEFER_MAX, and the reviews past the cap overflow as before", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const heads = Array.from({ length: DEFER_MAX / 2 + 1 }, (_, i) => i + 1);
  const [judged] = judgedHeads(1);
  const runs = [...heads.flatMap((n) => bothDeferred(n)), judgedChecks(judged), judgedVerify(371)];
  const { code, reruns, outputs } = await reconcile({ pulls: [...heads, judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  const placed = heads.slice(0, DEFER_MAX / 2 - 1);
  assert.deepEqual(reruns, [371, ...placed.flatMap((n) => [200 + n, 300 + n])], `the verify run takes 1 of the ${DEFER_MAX} places, ${placed.length} review heads the next ${DEFER_MAX - 2}`);
  assert.ok(Object.values(outputs).includes(`reconcile-rerun-371-2-${MAIN_TIP}`), "the verify run's record is named");
  assert.equal(outputs.clean, "");
  const said = log.mock.calls.map((c) => c.arguments[0]);
  for (const n of heads.slice(placed.length)) {
    assert.ok(said.includes(`reconcile: #${n}: its deferred reviews wait, only 1 of ${DEFER_MAX} recovery places left this pass`), `#${n}'s reviews overflow`);
  }
  assert.ok(!said.some((line) => String(line).includes("lane run 371 (.github/workflows/pr-verify.yml): its deferred run waits")), "the verify run never waits behind the reviews");
});

const HALF = Math.floor(DEFER_MAX / 2);
const verifyIds = (count) => Array.from({ length: count }, (_, i) => 371 + i);

test("at most half of DEFER_MAX deferred verify runs go first; the rest follow the re-run places as before", async (t) => {
  t.mock.method(console, "log", () => {});
  const ids = verifyIds(HALF + 2);
  const judged = judgedHeads(ids.length);
  const runs = [windowsLost(1), ...judged.map(judgedChecks), ...ids.map((id) => judgedVerify(id))];
  const { code, reruns } = await reconcile({ pulls: [1, ...judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [...ids.slice(0, HALF), 401, ...ids.slice(HALF)], `${HALF} verify runs, then the lost Windows run, then the other 2 verify runs`);
});

test("a deferred verify run on a head whose deferred reviews wait is not placed first, so the reviews go before it", async (t) => {
  t.mock.method(console, "log", () => {});
  const [judged] = judgedHeads(1);
  const judgesFirst = { ...deferredVerify(371), created_at: "2026-10-19T19:31:00Z" };
  assert.equal(judgesFirst.head_sha, MAIN_TIP, "a verify run is a workflow_run on main, so its head is the main tip, never #1's head");
  const runs = [...bothDeferred(1), judgesFirst, judgedChecks(judged), judgedVerify(372)];
  const { code, reruns } = await reconcile({ pulls: [1, judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [372, 201, 301, 371], "the verify run on a head with no waiting reviews first, then #1's reviews, then #1's verify run");
});

test("with more deferred verify runs than DEFER_MAX, deferred review sets still get recovery places", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const ids = verifyIds(DEFER_MAX + 2);
  const heads = Array.from({ length: Math.floor((DEFER_MAX - HALF) / 2) }, (_, i) => i + 1);
  const judged = judgedHeads(ids.length);
  const runs = [...heads.flatMap((n) => bothDeferred(n)), ...judged.map(judgedChecks), ...ids.map((id) => judgedVerify(id))];
  const { code, reruns } = await reconcile({ pulls: [...heads, ...judged].map((n) => pr(n)), runs, env: SWITCHES_OFF, now: RESET_S * 1000 + 61_000 });
  assert.equal(code, 0);
  const left = DEFER_MAX - HALF - 2 * heads.length;
  assert.deepEqual(reruns, [...ids.slice(0, HALF), ...heads.flatMap((n) => [200 + n, 300 + n]), ...ids.slice(HALF, HALF + left)], `${HALF} verify runs, then every review head's two reviews`);
  const said = log.mock.calls.map((c) => c.arguments[0]);
  assert.ok(!said.some((line) => /^reconcile: #\d+: its deferred reviews wait/.test(String(line))), "no review set waits");
  assert.ok(said.includes(`reconcile: lane run ${ids.at(-1)} (.github/workflows/pr-verify.yml): its deferred run waits, only 0 of ${DEFER_MAX} recovery places left this pass`), "the verify runs past the band wait");
});

test("pr-verify's deferral step prints the notice the reconciler reads, and runs only on a defer stop", () => {
  const text = readFileSync(new URL(`../../../${VERIFY}`, import.meta.url), "utf8");
  const step = new RegExp(`^ {6}- name: ${DEFER_STEP}\\n((?: {8}.*\\n)+)`, "m").exec(text)?.[1];
  assert.ok(step, `${VERIFY} names the step ${DEFER_STEP}`);
  assert.match(step, /^ {8}if: steps\.defer\.outputs\.cause == 'defer'$/m);
  assert.match(step, /^ {10}RESET: \$\{\{ steps\.defer\.outputs\.reset \}\}$/m);
  const line = /echo "(::notice title=pr-verify::.*)"$/m.exec(step)?.[1];
  assert.deepEqual(deferResets([{ title: "pr-verify", message: line.replace("${RESET}", "1800000000") }]), [1800000000]);
  assert.doesNotMatch(line, /::held: /, "a deferral is not a GitHub fault's hold");
});

test("the workflow has one scanned upload step for each record the plan can name", () => {
  const text = readFileSync(new URL("../../workflows/maintenance-reconcile-lost-runs.yml", import.meta.url), "utf8");
  const uploads = [...text.matchAll(/^ {6}- name: Record re-run ([0-9]+)$/gm)].map((m) => Number(m[1]));
  assert.deepEqual(uploads, Array.from({ length: RECORD_SLOTS }, (_, i) => i + 1));
  for (const n of uploads) {
    assert.match(text, new RegExp(`name: \\$\\{\\{ steps\\.plan\\.outputs\\.record-${n} \\}\\}`), `record-${n}`);
  }
});

test("a stopped review with no defer notice takes a re-run place now, as a switch stop does", async () => {
  const runs = [windowsLost(1), windowsLost(2), windowsLost(3), ...bothLanesStopped(4)];
  const { reruns } = await reconcile({ pulls: [1, 2, 3, 4].map((n) => pr(n)), runs, env: SWITCHES_OFF });
  assert.deepEqual(reruns, [401, 402, 403]);
});

test("the hosted callers print the gate's cause and reset in the stop notice the reconciler reads", () => {
  for (const file of [REVIEW, SECURITY_REVIEW]) {
    const text = readFileSync(new URL(`../../../${file}`, import.meta.url), "utf8");
    const line = /echo "::notice::a kill switch stops this (?:security )?review \(.*"$/m.exec(text)?.[0];
    assert.ok(line, file);
    const shown = line.replace("${CAUSE:-unreadable}", "defer").replace("${RESET:-none}", "1800000000");
    assert.deepEqual(deferResets([{ title: null, message: shown }]), [1800000000], file);
    assert.match(text, /^ {10}RESET: \$\{\{ steps\.kill\.outputs\.reset \}\}$/m, file);
  }
});

test("a lane's own switch keeps its re-run, with no read, and leaves the other lane's", async () => {
  const runs = [redChecks(101, sha(1)), stoppedRun(201, sha(1)), stoppedRun(301, sha(1), { path: SECURITY_REVIEW })];
  const { code, reruns, calls } = await reconcile({ pulls: [pr(1)], runs, env: { CLAUDE_REVIEW_DISABLED: "true" } });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [301]);
  assert.ok(!calls.some((c) => c.includes("/runs/201/jobs")), JSON.stringify(calls));
});

test("the security lane's own switch keeps its stopped run from a re-run, with no read, once the code review lane has had its", async () => {
  const runs = [redChecks(101, sha(1)), stoppedRun(201, sha(1), { attempt: 2 }), stoppedRun(301, sha(1), { path: SECURITY_REVIEW })];
  const { code, reruns, calls } = await reconcile({ pulls: [pr(1)], runs, env: { CLAUDE_SECURITY_REVIEW_DISABLED: "true" } });
  assert.equal(code, 0);
  assert.deepEqual(reruns, []);
  assert.ok(!calls.some((c) => c.includes("/runs/301/jobs")), JSON.stringify(calls));
});

test("a lane's switch stops at true in any case, as its caller's expression compares it", async () => {
  for (const value of ["true", "TRUE", "True"]) {
    const runs = [redChecks(101, sha(1)), stoppedRun(201, sha(1))];
    const { reruns } = await reconcile({ pulls: [pr(1)], runs, env: { CLAUDE_REVIEW_DISABLED: value } });
    assert.deepEqual(reruns, [], value);
  }
});

test("each lane's switch stops only at true, as its caller reads it", async () => {
  for (const value of ["", "false", "1"]) {
    const env = { CLAUDE_REVIEW_DISABLED: value };
    const { reruns } = await reconcile({ pulls: [pr(1)], runs: [redChecks(101, sha(1)), stoppedRun(201, sha(1))], env });
    assert.deepEqual(reruns, [201], value);
  }
  for (const [file, name] of REVIEW_SWITCHES) {
    const caller = readFileSync(new URL(`../../workflows/${file.slice(file.lastIndexOf("/") + 1)}`, import.meta.url), "utf8");
    assert.ok(caller.includes(`vars.${name} != 'true'`), name);
    assert.ok(caller.includes(`- name: ${REVIEW_STOP_STEP}`), file);
  }
  const reconciler = readFileSync(new URL("../../workflows/maintenance-reconcile-lost-runs.yml", import.meta.url), "utf8");
  for (const name of REVIEW_SWITCHES.values()) {
    assert.ok(reconciler.includes(`${name}: \${{ vars.${name} }}`), name);
  }
});

test("the lanes switch keeps every stopped review from being read or re-run", async () => {
  const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [redChecks(101, sha(1)), stoppedRun(201, sha(1))], env: { KILL_SWITCH: "" } });
  assert.equal(code, 0);
  assert.deepEqual(calls, []);
});

test("an upstream outage keeps the one re-run for later", async () => {
  const npmDown = { components: [{ name: "Package installation", status: "partial_outage", group: false }] };
  const { reruns } = await reconcile({ pulls: [pr(1)], runs: [redChecks(101, sha(1)), stoppedRun(201, sha(1))], upstream: { ...UPSTREAM_OK, [NPM_COMPONENTS]: npmDown } });
  assert.deepEqual(reruns, []);
});

test("only a stopped review on a head ci-status names is re-run", async () => {
  const cases = [
    [redChecks(101, sha(1)), stoppedRun(201, sha(1), {}, stoppedJobs({ review: "success" }))],
    [redChecks(101, sha(1)), stoppedRun(201, sha(1), {}, [stoppedJobs()[1], { id: 314, name: "PR Review / claude-review-status", status: "completed", conclusion: "success", steps: [] }])],
    [redChecks(101, sha(1)), stoppedRun(201, sha(1), {}, stoppedJobs({ report: "skipped" }))],
    [redChecks(101, sha(1)), stoppedRun(201, sha(1), {}, stoppedJobs({ kill: "failure" }))],
    [redChecks(101, sha(1)), stoppedRun(201, sha(1), { attempt: 2 })],
    [redChecks(101, sha(1)), stoppedRun(201, sha(1), { created: "2026-09-19T19:00:00Z" })],
    [failed(101, sha(1), { jobs: switchJobs({ message: "'x' has not finished" }) }), stoppedRun(201, sha(1))],
    [run(101, sha(1), { conclusion: "success" }), stoppedRun(201, sha(1))],
    [failed(101, sha(1), { jobs: switchJobs({ message: REVIEW_STOP_NOTE, lane: "failure" }), attempt: 2 }), stoppedRun(201, sha(1))],
  ];
  for (const runs of cases) {
    const { code, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs });
    assert.equal(code, 0, JSON.stringify(runs));
    assert.deepEqual(reruns, [], JSON.stringify(runs));
    assert.deepEqual(failedJobReruns, [], JSON.stringify(runs));
  }
});

test("a review run that changed since the plan is left alone", async () => {
  const stopped = stoppedRun(201, sha(1));
  const { reruns } = await reconcile({
    pulls: [pr(1)],
    runs: [redChecks(101, sha(1)), stopped],
    github: (g) => async (method, path, body) => (method === "GET" && path.endsWith("/actions/runs/201") ? { ...stopped, run_attempt: 2 } : g(method, path, body)),
  });
  assert.deepEqual(reruns, []);
});

test("the review-stop note is the text ci-status writes", () => {
  const workflow = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");
  assert.ok(workflow.includes(`did not run on $HEAD_SHA ($url): an API budget defer or ${REVIEW_STOP_NOTE}.`));
});

// Recorded from https://github.com/melodic-software/claude-code-plugins/actions/runs/44114943906 (check run 134151640257).
const RATE_HELD = fixture("annotations-rate-held.json");
const RESET_MS = Date.parse("2026-11-17T15:41:48Z");
const HELD_AT = "2026-11-17T15:30:00Z";
const rateHeldJobs = ({ review = "skipped", apply = "skipped", legNotes = RATE_HELD } = {}) => [
  {
    id: 321,
    name: "Check Kill Switch",
    status: "completed",
    conclusion: "success",
    steps: [
      { name: "Check the kill switch", status: "completed", conclusion: "success" },
      { name: REVIEW_STOP_STEP, status: "completed", conclusion: "skipped" },
    ],
  },
  { id: 322, name: "PR Review / Review Subscription", status: "completed", conclusion: "success", steps: [{ name: "Claude review", status: "completed", conclusion: review }], notes: legNotes },
  { id: 323, name: "PR Review / Publish Review", status: "completed", conclusion: "success", steps: [{ name: "Apply the hold", status: "completed", conclusion: apply }] },
];
const rateHeldRun = (id, head, opts = {}, jobs = rateHeldJobs()) => run(id, head, { path: REVIEW, conclusion: "success", created: HELD_AT, jobs, ...opts });
const rateHeldChecks = (id, head) =>
  failed(id, head, {
    created: HELD_AT,
    updated: HELD_AT,
    jobs: switchJobs({
      message: `'pr-review / claude-review-status' did not review ${head} (https://github.com/o/r/actions/runs/1): its 'PR Review / Review Subscription' leg held (the compare read of the merge base failed) ${RATE_HELD_NOTE}. Once GitHub's rate limit resets at 2026-11-17T15:41:48Z, a person on the trusted-actor list re-runs all jobs of https://github.com/o/r/actions/runs/1; ci-status re-runs when it finishes.`,
    }),
  });

test("a review whose leg held on a rate limit is re-run whole once, recorded, a minute past its reset", async () => {
  const { code, outputs, reruns, failedJobReruns, calls } = await reconcile({ pulls: [pr(1)], runs: [rateHeldChecks(101, sha(1)), rateHeldRun(201, sha(1))], now: RESET_MS + 61_000 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [201]);
  assert.deepEqual(failedJobReruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, "", ""]);
  assert.ok(calls.includes(`GET /repos/${REPO}/check-runs/322/annotations?per_page=100`), "the held leg's annotations are read");
});

test("a review whose leg held on a rate limit waits until a minute past its reset", async () => {
  for (const now of [RESET_MS - 600_000, RESET_MS + 59_000]) {
    const { code, outputs, reruns } = await reconcile({ pulls: [pr(1)], runs: [rateHeldChecks(101, sha(1)), rateHeldRun(201, sha(1))], now });
    assert.equal(code, 0);
    assert.deepEqual(reruns, [], new Date(now).toISOString());
    assert.deepEqual(records(outputs), ["", "", ""]);
  }
});

test("a rate-held review is re-run only at attempt 1, and never when it reviewed or held for another cause", async () => {
  const noLimit = RATE_HELD.filter((a) => !/x-ratelimit/i.test(a.message));
  const cases = [
    rateHeldRun(201, sha(1), { attempt: 2 }),
    rateHeldRun(201, sha(1), {}, rateHeldJobs({ review: "success", apply: "success" })),
    rateHeldRun(201, sha(1), {}, rateHeldJobs({ apply: "success" })),
    rateHeldRun(201, sha(1), {}, rateHeldJobs({ legNotes: noLimit })),
  ];
  for (const review of cases) {
    const { code, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [rateHeldChecks(101, sha(1)), review], now: RESET_MS + 61_000 });
    assert.equal(code, 0, JSON.stringify(review.jobs));
    assert.deepEqual([...reruns, ...failedJobReruns], [], JSON.stringify(review.jobs));
  }
});

test("the lane's own switch keeps a rate-held review from its re-run", async () => {
  const { reruns } = await reconcile({ pulls: [pr(1)], runs: [rateHeldChecks(101, sha(1)), rateHeldRun(201, sha(1))], now: RESET_MS + 61_000, env: { CLAUDE_REVIEW_DISABLED: "true" } });
  assert.deepEqual(reruns, []);
});

test("the rate-held note is the text ci-status writes", () => {
  const workflow = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");
  const limit = /cause="\$cause (on a GitHub API rate limit)"/.exec(workflow)?.[1];
  const tail = /did not review \$HEAD_SHA \(\$url\): its \$cause(, so it ran no review that counts)\./.exec(workflow)?.[1];
  assert.equal(`${limit}${tail}`, RATE_HELD_NOTE);
});

test("a ci-status past attempt 1 with no review stop stays with a person", async () => {
  await withLaneList(async (env) => {
    const { reruns, failedJobReruns } = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs(), attempt: 2 })], env });
    assert.deepEqual([...reruns, ...failedJobReruns], []);
  });
});

test("a hosted review run that is not a failed first attempt has no jobs read", async () => {
  for (const r of [run(203, sha(1), { path: REVIEW, conclusion: "success" }), gated(203, sha(1), { attempt: 2 })]) {
    const { calls } = await reconcile({ pulls: [pr(1)], runs: [r] });
    assert.ok(!calls.some((c) => c.includes("/runs/203/jobs")), JSON.stringify(calls));
  }
});

const notStarted = (id) => ({ ...verifyRun(id), jobs: [{ name: "verify", status: "completed", conclusion: "cancelled", steps: [] }] });
const settledRuns = () => [
  notStarted(202),
  verdictRun(401, { jobs: [verdictJob("Download the verdict")] }),
  verdictRun(402, { jobs: [verdictJob(), { id: 4009, name: "dispatch", status: "completed", conclusion: "failure", steps: [] }] }),
];
const SETTLED = [
  { id: 202, reason: "before any of its jobs started" },
  { id: 401, reason: "" },
  { id: 402, reason: "" },
];
const jobReads = (calls) => calls.filter((c) => /\/attempts\/1\/jobs\?/.test(c)).map((c) => Number(/runs\/([0-9]+)\//.exec(c)[1])).sort();
const ids = (settled) => settled.runs.map((r) => r.id).sort();
const carryOf = (runs, version = SETTLED_VERSION, jobs = [], passes = undefined) => JSON.stringify({ version, repository: REPO, runs, jobs, passes });

test("a pass reads the attempt-1 jobs only of runs the last pass did not settle", async () => {
  const toRerun = [verifyRun(201), verdictRun(403)];
  const first = await reconcile({ pulls: [], runs: [...settledRuns(), ...toRerun], carry: null });
  assert.equal(first.code, 0);
  assert.deepEqual(jobReads(first.calls), [201, 202, 401, 402, 403]);
  assert.deepEqual([...first.settled.runs].sort((a, b) => a.id - b.id), SETTLED);
  assert.deepEqual(first.reruns, [201]);
  assert.deepEqual(first.failedJobReruns, [403]);
  const carry = carryOf([...first.settled.runs, { id: 999, reason: "" }]);
  const second = await reconcile({ pulls: [], runs: [...settledRuns(), ...toRerun, verdictRun(404, { jobs: [verdictJob("Download the verdict")] })], carry });
  assert.equal(second.code, 0);
  assert.deepEqual(jobReads(second.calls), [201, 403, 404]);
  assert.deepEqual(ids(second.settled), [202, 401, 402, 404]);
  assert.deepEqual(second.reruns, [201]);
  assert.deepEqual(second.failedJobReruns, [403]);
});

test("a carried lane hold is still named in the summary with its reason", async () => {
  const dir = tempDir("reconcile-summary-");
  try {
    const summary = path.join(dir, "summary.md");
    writeFileSync(summary, "");
    const held = { id: 202, reason: "after its verdict write started, so a re-run would judge the head again" };
    const { calls } = await reconcile({ pulls: [], runs: [notStarted(202)], carry: carryOf([held]), env: { GITHUB_STEP_SUMMARY: summary } });
    assert.deepEqual(jobReads(calls), []);
    const text = readFileSync(summary, "utf8");
    assert.match(text, /lane run 202 \(\.github\/workflows\/pr-verify\.yml\) ended cancelled after its verdict write started, so a re-run would judge the head again; not re-run/);
    assert.doesNotMatch(text, /nothing lost/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a short or unfinished listing, or a cut step list, is not settled", async () => {
  const cut = { ...verdictJob("Download the verdict"), steps: verdictJob("Download the verdict").steps.slice(0, -1) };
  const runs = [
    { ...notStarted(202), jobs: [], jobsTotal: 1 },
    { ...notStarted(203), jobsTotal: 2 },
    { ...notStarted(204), jobs: [{ name: "verify", status: "completed", conclusion: null, steps: [] }] },
    verdictRun(401, { jobs: [cut] }),
    verdictRun(402, { jobs: [] }),
    verdictRun(403, { jobs: [verdictJob("Download the verdict", { conclusion: null })] }),
    intakeRun(302, { jobs: [] }),
    intakeRun(303, { jobs: [intakeJob("apply-verdict", null)] }),
  ];
  const { code, settled, reruns, failedJobReruns } = await reconcile({ pulls: [], runs, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(settled.runs, []);
  assert.deepEqual(reruns, []);
  assert.deepEqual(failedJobReruns, []);
});

test("a carry that cannot be read, names another repository or has another version reads every run", async () => {
  for (const carry of [
    "not json",
    JSON.stringify({ version: SETTLED_VERSION, repository: "other/repo", runs: SETTLED, jobs: [] }),
    carryOf(SETTLED, SETTLED_VERSION - 1),
    carryOf([202, 401, 402]),
    JSON.stringify({ version: SETTLED_VERSION, repository: REPO, runs: SETTLED }),
    carryOf(SETTLED, SETTLED_VERSION, [{ id: 101, attempt: 1, head: "main", updated_at: "x", jobs: [] }]),
    carryOf(SETTLED, SETTLED_VERSION, [], {}),
    carryOf(SETTLED, SETTLED_VERSION, [], [{ pr: 1, head: sha(1), runs: [], expires_at: PASS_EXPIRES }]),
    carryOf(SETTLED, SETTLED_VERSION, [], [{ pr: 1, head: sha(1), runs: [{ id: PASS_RUN, started_at: null }], expires_at: PASS_EXPIRES }]),
  ]) {
    const { code, calls, settled } = await reconcile({ pulls: [], runs: settledRuns(), carry });
    assert.equal(code, 0);
    assert.deepEqual(jobReads(calls), [202, 401, 402]);
    assert.deepEqual(ids(settled), [202, 401, 402]);
  }
});

test("a carry is taken from the newest trusted pass, past a pull_request run or another branch's run", async () => {
  const carryRuns = [
    { ...LAST_PASS, id: 901, event: "pull_request" },
    { ...LAST_PASS, id: 902, head_branch: "feat/x" },
  ];
  const { code, calls } = await reconcile({ pulls: [], runs: settledRuns(), carry: carryOf(SETTLED), carryRuns });
  assert.equal(code, 0);
  assert.deepEqual(jobReads(calls), []);
  assert.ok(!calls.some((c) => /runs\/90[12]\/artifacts/.test(c)));
});

test("a carry whose download fails reads every run", async () => {
  const download = () => {
    throw new Error("gh run download failed");
  };
  const { code, calls } = await reconcile({ pulls: [], runs: settledRuns(), carry: carryOf(SETTLED), download });
  assert.equal(code, 0);
  assert.deepEqual(jobReads(calls), [202, 401, 402]);
});

test("the carry's run artifacts are listed once, and a listing that gives the carry no id reads every run", async () => {
  const downloads = [];
  const download = (id) => {
    downloads.push(id);
    return carryOf(SETTLED);
  };
  const listed = await reconcile({ pulls: [], runs: settledRuns(), carry: carryOf(SETTLED), download });
  assert.equal(listed.code, 0);
  assert.deepEqual(jobReads(listed.calls), [], "the carried runs are not read again");
  assert.equal(listed.calls.filter((c) => c.includes("/actions/runs/900/artifacts")).length, 1, "one artifact listing of the carry's run");
  assert.deepEqual(downloads, [CARRY_ARTIFACT], "plan downloads artifact 4242 by id");
  const noId = (github) => async (method, apiPath, body) =>
    apiPath === `/repos/${REPO}/actions/runs/900/artifacts?per_page=100` ? { total_count: 1, artifacts: [{ name: "reconcile-settled-runs", expired: false }] } : github(method, apiPath, body);
  const unread = await reconcile({ pulls: [], runs: settledRuns(), carry: carryOf(SETTLED), github: noId, download: () => assert.fail("no id, no download") });
  assert.equal(unread.code, 0);
  assert.deepEqual(jobReads(unread.calls), [202, 401, 402]);
});

test("a lane run listing no job settles only once its last change is a pass interval old", async () => {
  const empty = (id, updated) => ({ ...verifyRun(id, { conclusion: "startup_failure", updated }), jobs: [] });
  const fresh = new Date(NOW - 5 * 60_000).toISOString();
  const old = new Date(NOW - 60 * 60_000).toISOString();
  const { code, settled, reruns } = await reconcile({ pulls: [], runs: [empty(205, fresh), empty(206, old)], carry: null });
  assert.equal(code, 0);
  assert.deepEqual(ids(settled), [206]);
  assert.deepEqual(reruns, []);
});

test("a failed job that lost its runner with no steps listed is held but not settled", async () => {
  const lost = {
    id: 5001,
    name: "verify",
    status: "completed",
    conclusion: "failure",
    runner_id: 7,
    steps: [],
    notes: [{ annotation_level: "failure", message: "The self-hosted runner lost communication with the server." }],
  };
  const { code, settled, reruns } = await reconcile({ pulls: [], runs: [{ ...verifyRun(207), jobs: [lost] }], carry: null });
  assert.equal(code, 0);
  assert.deepEqual(settled.runs, []);
  assert.deepEqual(reruns, []);
});

test("a lane run deferred for want of a place is not read again while it stays at attempt 1", async () => {
  const lostJob = (id) => [
    {
      id,
      name: "verify",
      status: "completed",
      conclusion: "failure",
      runner_id: 3,
      steps: [
        { name: "Set up job", status: "completed", conclusion: "success" },
        { name: "Check the trigger", status: "completed", conclusion: "failure" },
        { name: "Judge the pull request", status: "completed", conclusion: "skipped" },
        { name: "Upload the verdict", status: "completed", conclusion: "skipped" },
        { name: "Complete job", status: "completed", conclusion: "success" },
      ],
    },
  ];
  const lost = (id) => ({ ...verifyRun(id, { conclusion: "failure", created: `2026-10-19T19:0${206 - id}:00Z` }), jobs: lostJob(id * 10) });
  const first = await reconcile({ pulls: [], runs: [201, 202, 203, 204, 205].map(lost), carry: null });
  assert.equal(first.code, 0);
  assert.deepEqual(first.reruns, [205, 204, 203]);
  assert.deepEqual(jobReads(first.calls), [201, 202, 203, 204, 205]);
  const rerun = (id) => ({ ...lost(id), conclusion: "success", run_attempt: 2, updated_at: "2026-10-19T19:50:00Z" });
  const second = await reconcile({ pulls: [], runs: [lost(201), lost(202), rerun(203), rerun(204), rerun(205)], carry: JSON.stringify(first.settled) });
  assert.equal(second.code, 0);
  assert.deepEqual(jobReads(second.calls), []);
  assert.deepEqual(second.reruns, [202, 201]);
  const running = (id) => ({ ...lost(id), status: "in_progress", conclusion: null, run_attempt: 2, updated_at: "2026-10-19T19:50:00Z" });
  const held = await reconcile({ pulls: [], runs: [lost(201), lost(202), running(203), running(204), running(205)], carry: JSON.stringify(first.settled) });
  assert.equal(held.code, 0);
  assert.deepEqual(jobReads(held.calls), []);
  assert.deepEqual(held.reruns, []);
  assert.deepEqual(
    held.settled.jobs.filter((e) => e.attempt === 1).map((e) => e.id).sort(),
    [201, 202],
    "a run deferred again keeps its carried read",
  );
  const third = await reconcile({ pulls: [], runs: [lost(201), lost(202), running(203), running(204), running(205)], carry: JSON.stringify(held.settled) });
  assert.deepEqual(jobReads(third.calls), []);
  const changed = await reconcile({ pulls: [], runs: [{ ...lost(201), updated_at: "2026-10-19T19:55:00Z" }, lost(202)], carry: JSON.stringify(first.settled) });
  assert.deepEqual(jobReads(changed.calls), [201]);
  assert.deepEqual(changed.reruns, [202, 201]);
});

const jobStep = (number, name, conclusion) => ({ name, number, status: "completed", conclusion });
const finalJob = (id, name, conclusion, middle) => ({
  id,
  name,
  status: "completed",
  conclusion,
  run_attempt: 1,
  runner_id: 3,
  steps: [jobStep(1, "Set up job", "success"), ...middle.map(([n, c], i) => jobStep(i + 2, n, c)), jobStep(middle.length + 2, "Complete job", "success")],
});
const realJobs = [
  finalJob(8001, "lint-repo", "success", [["Run the linters", "success"]]),
  finalJob(8002, "test-node", "failure", [["Install dependencies", "success"], ["Run the tests", "failure"]]),
  finalJob(8003, "ci-status", "failure", [["Check the lanes", "failure"]]),
];
const infraJobs = [
  finalJob(8001, "lint-repo", "success", [["Run the linters", "success"]]),
  finalJob(8002, "test-node", "failure", [["Install dependencies", "cancelled"], ["Run the tests", "skipped"]]),
  finalJob(8003, "ci-status", "failure", [["Check the lanes", "failure"]]),
];
const latestReads = (calls) => calls.filter((c) => /\/jobs\?filter=latest/.test(c)).map((c) => Number(/runs\/([0-9]+)\//.exec(c)[1]));

test("a red head's job read is carried, and the next pass makes the same plan without reading it", async () => {
  const runs = [failed(101, sha(1), { jobs: realJobs })];
  const first = await reconcile({ pulls: [pr(1)], runs, carry: null });
  assert.equal(first.code, 0);
  assert.deepEqual(latestReads(first.calls), [101]);
  assert.deepEqual(first.failedJobReruns, [101]);
  assert.deepEqual(
    first.settled.jobs.map((e) => [e.id, e.attempt, e.head, e.updated_at, e.jobs.length]),
    [[101, 1, sha(1), "2026-10-19T19:30:00Z", 3]],
  );
  const second = await reconcile({ pulls: [pr(1)], runs, carry: JSON.stringify(first.settled) });
  assert.equal(second.code, 0);
  assert.deepEqual(latestReads(second.calls), []);
  assert.deepEqual(second.failedJobReruns, first.failedJobReruns);
  assert.deepEqual(second.reruns, first.reruns);
  assert.deepEqual(second.settled.jobs, first.settled.jobs);
});

test("a carried job read still waits on the status pages each pass", async () => {
  const runs = [failed(101, sha(1), { jobs: infraJobs })];
  const held = await reconcile({ pulls: [pr(1)], runs, carry: null, upstream: { [NPM_STATUS_URL]: NPM_DOWN, [GITHUB_STATUS_URL]: GITHUB_OK } });
  assert.deepEqual(held.failedJobReruns, []);
  const live = await reconcile({ pulls: [pr(1)], runs, carry: null });
  const carried = await reconcile({ pulls: [pr(1)], runs, carry: JSON.stringify(held.settled) });
  assert.deepEqual(live.failedJobReruns, [101]);
  assert.deepEqual(carried.failedJobReruns, live.failedJobReruns);
  assert.deepEqual(latestReads(carried.calls), []);
});

test("a new attempt, a new run, a changed run or a carry for another head reads the jobs again", async () => {
  const first = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: realJobs })], carry: null });
  const carry = JSON.stringify(first.settled);
  const otherHead = JSON.stringify({ ...first.settled, jobs: first.settled.jobs.map((e) => ({ ...e, head: sha(9) })) });
  const cases = [
    [[failed(101, sha(1), { jobs: realJobs, attempt: 2 })], carry, [101]],
    [[failed(101, sha(1), { jobs: realJobs, updated: "2026-10-19T19:45:00Z" })], carry, [101]],
    [[failed(101, sha(1), { jobs: realJobs }), failed(102, sha(1), { jobs: realJobs, created: "2026-10-19T19:10:00Z" })], carry, [102]],
    [[failed(101, sha(1), { jobs: realJobs })], otherHead, [101]],
  ];
  for (const [runs, given, read] of cases) {
    const live = await reconcile({ pulls: [pr(1)], runs, carry: null });
    const withCarry = await reconcile({ pulls: [pr(1)], runs, carry: given });
    assert.deepEqual(latestReads(withCarry.calls), read);
    assert.deepEqual(withCarry.failedJobReruns, live.failedJobReruns);
    assert.deepEqual(withCarry.reruns, live.reruns);
  }
});

test("a job read that is not whole and final, or is empty, is not carried", async () => {
  const cut = realJobs.map((j) => (j.name === "test-node" ? { ...j, steps: j.steps.slice(0, -1) } : j));
  const unfinished = realJobs.map((j) => (j.name === "lint-repo" ? { ...j, status: "in_progress", conclusion: null } : j));
  for (const jobs of [cut, unfinished, MIXED_JOBS, []]) {
    const { code, settled } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs })], carry: null });
    assert.equal(code, 0);
    assert.deepEqual(settled.jobs, []);
  }
});

const RERUN_NOTE = "ci-status re-runs when the review finishes.";
const PENDING_LINE = (check = "pr-review / claude-review-status", head = sha(1), tail = RERUN_NOTE) =>
  `'${check}' has not finished on ${head} (https://github.com/${REPO}/actions/runs/201). ${tail}`;
const MISSING_NOTE = "ci-status does not wait for a lane with no run; pr-dispatch-feedback re-runs ci-status a few minutes after the review finishes, so no manual re-run is needed.";
const MISSING_LINE = (check = "pr-review / claude-review-status", file = "pr-review-hosted.yml", head = sha(1), tail = MISSING_NOTE) =>
  `'${check}' is missing: no ${file} run on ${head} yet. ${tail}`;
const pendingJobs = (notes = [PENDING_LINE()]) => stopJobs({ notes });
const reviewRuns = ({ updated = "2026-10-19T19:30:00Z", status = "completed" } = {}) => [
  run(201, sha(1), { path: REVIEW, conclusion: "success", updated }),
  run(202, sha(1), { path: SECURITY_REVIEW, conclusion: status === "completed" ? "success" : null, status, updated }),
];

test("a ci-status a running or missing review failed is re-run once both reviews finished past the backoff, recorded, for any PR", async () => {
  const notes = [[PENDING_LINE()], [PENDING_LINE(), PENDING_LINE("pr-review-security / security-review")], [MISSING_LINE()], [PENDING_LINE(), MISSING_LINE("pr-review-security / security-review", "pr-review-security-hosted.yml")]];
  for (const lines of notes) {
    const { code, outputs, reruns, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: pendingJobs(lines) }), ...reviewRuns()] });
    assert.equal(code, 0);
    assert.deepEqual(failedJobReruns, [101]);
    assert.deepEqual(reruns, []);
    assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, "", ""]);
  }
});

test("a pending-only red on a lanes App PR is a Pending re-run", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  await withLaneList(async (env) => {
    const { code, outputs, failedJobReruns } = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: pendingJobs() }), ...reviewRuns()], env });
    assert.equal(code, 0);
    assert.deepEqual(failedJobReruns, [101]);
    assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, "", ""]);
  });
  const lines = log.mock.calls.map((c) => String(c.arguments[0]));
  assert.ok(lines.includes("reconcile: #1: re-ran the failed jobs of run 101 (.github/workflows/pr-require-checks.yml) attempt 1: ci-status failed on a review that has since finished"));
  assert.ok(!lines.some((l) => l.includes("kill switch")));
});

test("the pending backoff ends exactly PENDING_BACKOFF_MINUTES after the last review completed", async () => {
  const at = (ms) => new Date(NOW - ms).toISOString().replace(".000Z", "Z");
  const edge = PENDING_BACKOFF_MINUTES * 60_000;
  const ready = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: pendingJobs() }), ...reviewRuns({ updated: at(edge) })] });
  assert.deepEqual(ready.failedJobReruns, [101]);
  const early = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: pendingJobs() }), ...reviewRuns({ updated: at(edge - 1000) })] });
  assert.deepEqual(early.failedJobReruns, []);
  const [code, security] = reviewRuns({ updated: at(edge) });
  const mixed = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: pendingJobs() }), code, { ...security, updated_at: at(edge - 1000) }] });
  assert.deepEqual(mixed.failedJobReruns, []);
});

test("a pending-review ci-status is not re-run inside the backoff, while a review runs or never ran, at attempt 2, or beside another failure", async () => {
  const cases = [
    { runs: [failed(101, sha(1), { jobs: pendingJobs() }), ...reviewRuns({ updated: "2026-10-19T19:50:00Z" })] },
    { runs: [failed(101, sha(1), { jobs: pendingJobs() }), ...reviewRuns({ status: "in_progress" })] },
    { runs: [failed(101, sha(1), { jobs: pendingJobs([MISSING_LINE("pr-review-security / security-review", "pr-review-security-hosted.yml")]) }), reviewRuns()[0]] },
    { runs: [failed(101, sha(1), { jobs: pendingJobs(), attempt: 2 }), ...reviewRuns()] },
    { runs: [failed(101, sha(1), { jobs: pendingJobs([PENDING_LINE(), "the pull request title is not in Conventional Commits form"]) }), ...reviewRuns()] },
    { runs: [failed(101, sha(1), { jobs: pendingJobs([PENDING_LINE(), STOP_LINE()]) }), ...reviewRuns()], statuses: cleared() },
  ];
  for (const setup of cases) {
    const { code, calls } = await reconcile({ pulls: [pr(1)], ...setup });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  }
});

test("a lanes App PR's ci-status the kill switch failed at attempt 2 is named for a person, not re-run", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  await withLaneList(async (env) => {
    const { code, calls } = await reconcile({ pulls: [lanePr(1)], runs: [failed(101, sha(1), { jobs: switchJobs(), attempt: 2 })], env });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  });
  const lines = log.mock.calls.map((c) => String(c.arguments[0]));
  assert.ok(lines.includes("reconcile: #1: ci-status failed on the kill switch at attempt 2; a re-run needs a person on the trusted-actor list"));
});

test("ci-status's review-lane step still writes the pending and missing notes the reconciler matches", () => {
  const workflow = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");
  const step = /- name: Require both review lanes on this head\n(?:(?:[ ]{8,}.*)?\n)+/.exec(workflow)?.[0] ?? "";
  const line = step.split("\n").find((l) => l.includes(`has not finished on $HEAD_SHA ($url)`));
  assert.ok(line, "the pending error line is in the step");
  const text = /echo "::error::(.*)"$/.exec(line.trim())?.[1] ?? "";
  const note = (/\n[ ]+rerun_note="(.*)"\n/.exec(step)?.[1] ?? "").replace("${waited}", "480");
  const written = text.replace("$check", "pr-review / claude-review-status").replace("$HEAD_SHA", sha(1)).replace("$url", `https://github.com/${REPO}/actions/runs/201`).replace("$rerun_note", note);
  assert.match(written, PENDING_REVIEW_NOTE);
  assert.equal(written, PENDING_LINE());
  const missing = step.split("\n").find((l) => l.includes("is missing: no $file run on $HEAD_SHA yet."));
  assert.ok(missing, "the missing error line is in the step");
  const absent = (/echo "::error::(.*)"$/.exec(missing.trim())?.[1] ?? "").replace("$check", "pr-review / claude-review-status").replace("$file", "pr-review-hosted.yml").replace("$HEAD_SHA", sha(1)).replace("$missing_note", /\n[ ]+missing_note="(.*)"\n/.exec(step)?.[1] ?? "");
  assert.match(absent, MISSING_REVIEW_NOTE);
  assert.equal(absent, MISSING_LINE());
  const before = "ci-status re-runs when the review finishes.";
  assert.match(PENDING_LINE(undefined, undefined, before), PENDING_REVIEW_NOTE);
  assert.match(MISSING_LINE(undefined, undefined, undefined, before), MISSING_REVIEW_NOTE);
  assert.match(step, /\n[ ]+exit "\$failed"\n/);
});

test("the pending backoff is at least rerun-ci-status's time limit", () => {
  const workflow = readFileSync(new URL("../../workflows/pr-dispatch-feedback.yml", import.meta.url), "utf8");
  const job = /\n {2}rerun-ci-status:\n(?:(?: {4}.*)?\n)+/.exec(workflow)?.[0] ?? "";
  const limit = Number(/\n {4}timeout-minutes: ([0-9]+)\n/.exec(job)?.[1]);
  assert.ok(limit > 0, "rerun-ci-status sets timeout-minutes");
  assert.ok(PENDING_BACKOFF_MINUTES >= limit);
});

const FLOOR_RECORDED = fixture("annotations-floor.json");
const RESET_PASSED = "2026-10-19T19:30:00Z";
const ISO_TIME = /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z/g;
const resetAt = (notes, at) => notes.map((a) => ({ ...a, message: a.message.replace(ISO_TIME, at) }));
const FLOOR = Object.fromEntries(Object.entries(FLOOR_RECORDED).map(([key, notes]) => [key, resetAt(notes, RESET_PASSED)]));
const floorStatus = (notes = FLOOR["ci-status-133584509558"]) => [
  { id: 601, name: "Lint Repo", status: "completed", conclusion: "success", steps: [] },
  { id: 602, name: "CI Status", status: "completed", conclusion: "failure", steps: [], notes },
];
const markLanes = (notes = FLOOR["mark-lanes-133589388248"]) => [
  {
    id: 611,
    name: "Mark Lanes",
    status: "completed",
    conclusion: "failure",
    steps: [
      { name: "Set up job", number: 1, status: "completed", conclusion: "success" },
      { name: "Mark the lanes in flight", number: 2, status: "completed", conclusion: "failure" },
      { name: "Complete job", number: 3, status: "completed", conclusion: "success" },
    ],
    notes,
  },
  { id: 612, name: "CI Status", status: "completed", conclusion: "failure", steps: [], notes: FLOOR["ci-status-133592162315"] },
];
const GATED_LINE = "#1 carries 'human-gated'. Removing the label approves this pull request; ci-status re-runs on the unlabel.";
const failure = (message) => ({ annotation_level: "failure", message });
const SERVER_HOLD_LINE =
  "GitHub answered HTTP 502 with a Retry-After, which holds 'gh api x' until 2026-11-17T17:41:50Z, and this read has made its 3 sends; a re-run after 2026-11-17T17:41:50Z is needed.";

test("a CI Status that failed alone at the rate-limit floor has its failed jobs re-run once, recorded", async () => {
  const { code, failedJobReruns, reruns, outputs } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: floorStatus() })] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [101]);
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, "", ""]);
});

test("a Mark Lanes refusal at the floor is re-run before lane runs; a real Mark Lanes failure waits behind them as a flake", async () => {
  const lanes = [201, 202, 203].map((id, i) => verifyRun(id, { created: `2026-10-19T19:3${i}:00Z` }));
  const floor = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: markLanes() }), ...lanes] });
  assert.deepEqual(floor.failedJobReruns, [101]);
  assert.deepEqual(floor.reruns, [201, 202]);
  assert.deepEqual(records(floor.outputs), [`reconcile-rerun-101-2-${sha(1)}`, `reconcile-rerun-201-2-${MAIN_TIP}`, `reconcile-rerun-202-2-${MAIN_TIP}`]);
  const real = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: markLanes([failure("Process completed with exit code 1."), failure("ci-lanes is not a status this run may write.")]) }), ...lanes] });
  assert.deepEqual(real.failedJobReruns, []);
  assert.deepEqual(real.reruns, [201, 202, 203]);
});

test("a CI Status failure that is not only the floor's is not re-run", async (t) => {
  t.mock.method(console, "log", () => {});
  const cases = [
    ["a real error beside a refusal", floorStatus([...FLOOR["ci-status-133584509558"], failure(GATED_LINE)])],
    ["a real error alone", floorStatus([failure("Process completed with exit code 1."), failure(GATED_LINE)])],
    ["a server error's Retry-After hold", floorStatus([failure("'gh api x' was not sent: GitHub answered HTTP 502 with a Retry-After; no call to it before 2026-11-16T21:19:18Z")])],
    ["a server error's Retry-After past ci-status's read wait", floorStatus([failure(SERVER_HOLD_LINE), failure("could not read #1; re-run this run.")])],
  ];
  for (const [what, jobs] of cases) {
    const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs })] });
    assert.equal(code, 0, what);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), [], what);
  }
});

test("a floor failure is re-run once: not at attempt 2, nor past the lookback", async () => {
  for (const opts of [{ attempt: 2 }, { created: "2026-10-18T19:00:00Z" }]) {
    const { code, calls } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: floorStatus(), ...opts })] });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  }
});

test("a floor failure on a closed or draft PR, or on a head the PR has moved from, is left alone", async () => {
  const runs = [failed(101, sha(1), { jobs: floorStatus() })];
  for (const pulls of [[], [pr(1, { draft: true })], [{ ...pr(1), head: { ...pr(1).head, sha: sha(2) } }]]) {
    const { code, calls } = await reconcile({ pulls, runs });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  }
  for (const changed of [{ state: "closed" }, { head: { ...pr(1).head, sha: sha(2) } }]) {
    const moved = (github) => async (method, apiPath, body) => (method === "GET" && apiPath.endsWith("/pulls/1") ? { ...pr(1), ...changed } : github(method, apiPath, body));
    const { code, outputs, failedJobReruns } = await reconcile({ pulls: [pr(1)], runs, github: moved });
    assert.equal(code, 0);
    assert.equal(outputs["record-1"], `reconcile-rerun-101-2-${sha(1)}`, "the plan took it");
    assert.deepEqual(failedJobReruns, []);
  }
});

test("a review a kill switch stopped on a floor-failed head is re-run in the same pass as its checks run, and only at its first attempt", async () => {
  const first = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: floorStatus() }), stoppedRun(201, sha(1))] });
  assert.deepEqual(first.failedJobReruns, [101]);
  assert.deepEqual(first.reruns, [201], "the floored CI Status could not name the stop, so the review's own jobs do");
  assert.deepEqual(records(first.outputs), [`reconcile-rerun-101-2-${sha(1)}`, `reconcile-rerun-201-2-${sha(1)}`, ""]);
  const again = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: floorStatus() }), stoppedRun(201, sha(1), { attempt: 2 })] });
  assert.deepEqual(again.failedJobReruns, [101]);
  assert.deepEqual(again.reruns, []);
});

test("a pass that defers floor work writes no clean, so the pacer runs the next tick; deferred flakes still write it", async () => {
  const pulls = [1, 2, 3, 4].map((n) => pr(n));
  const floors = await reconcile({ pulls, runs: [1, 2, 3, 4].map((n) => failed(100 + n, sha(n), { jobs: floorStatus() })) });
  assert.deepEqual(floors.failedJobReruns, [101, 102, 103]);
  assert.equal(floors.outputs.clean, "");
  const flakes = await reconcile({ pulls, runs: [1, 2, 3, 4].map((n) => failed(100 + n, sha(n), { jobs: MIXED_JOBS, updated: "2026-10-19T19:00:00Z" })) });
  assert.deepEqual(flakes.failedJobReruns, [101, 102, 103]);
  assert.equal(flakes.outputs.clean, "true");
});

test("each rate guard still words its floor refusal as the reconciler matches it", () => {
  assert.ok(floorNoted([failure(new RateLimitStop("'gh api repos/o/r/pulls/1/files'", "core", 1794864751).message)]));
  const guard = readFileSync(new URL("../../actions/log-api-budget/rate-guard.mjs", import.meta.url), "utf8");
  for (const what of ["at or under its stop-floor share ${stopFloor} (status ${response.status})", "hit GitHub's ${poolLabel(verdict.pool)} rate limit (status ${response.status})"]) {
    assert.ok(guard.includes(what), what);
  }
  assert.ok(guard.includes("${method} ${url} ${what}: no call to it before ${resetLabel(verdict.reset)}"));
  assert.match("GET u left GitHub's core API 65 of 5000 requests, at or under its stop-floor share 0.02 (status 200): no call to it before 2026-11-16T20:32:29Z (x-ratelimit-reset); this step fails", FLOOR_NOTE);
  assert.match("GET u hit GitHub's core API rate limit (status 403): no call to it before 2026-11-16T20:32:29Z (x-ratelimit-reset); this step fails", FLOOR_NOTE);
  const checks = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");
  assert.ok(checks.includes(`'$2' was not sent: GitHub's $(api_budget_label "$1") rate limit holds until $(api_budget_when "$until")`));
  assert.ok(checks.includes(`'$4' hit GitHub's $(api_budget_label "$1") rate limit: no call to it before $(api_budget_when "$2") ($3)`));
});

const BLOCKS = FLOOR_RECORDED["ci-status-134228143898"];
const BLOCKS_PASSED = FLOOR["ci-status-134228143898"];
const BLOCKS_LINE = BLOCKS.find((a) => a.message.startsWith("GitHub's core API rate limit blocks 'gh api repos/melodic-software/claude-code-plugins/pulls/16886'")).message;

test("ci-status's read wait still words its floor refusal as the recorded run wrote it, and the reconciler matches it", () => {
  const checks = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");
  const echoed = (tail) => {
    const line = checks.split("\n").find((l) => l.includes(`echo "::error::GitHub's $pool API rate limit blocks 'gh api $*' until $at, ${tail}`));
    assert.ok(line, `the ${tail} refusal is in the workflow`);
    return /echo "::error::(.*)" >&9$/.exec(line.trim())?.[1] ?? "";
  };
  const written = echoed("past the")
    .replace("$pool", "core")
    .replace("$*", "repos/melodic-software/claude-code-plugins/pulls/16886")
    .replaceAll("$at", "2026-11-17T17:41:50Z")
    .replace(`$(jq -rn --argjson t "$deadline" '$t | todate')`, "2026-11-17T17:38:49Z");
  assert.equal(written, BLOCKS_LINE);
  assert.match(written, FLOOR_NOTE);
  const sends = echoed("and this read").replace("$pool", "core").replace("$*", "repos/o/r/pulls/1").replaceAll("$at", "2026-11-17T17:41:50Z");
  assert.equal(sends, "GitHub's core API rate limit blocks 'gh api repos/o/r/pulls/1' until 2026-11-17T17:41:50Z, and this read has made its 3 sends; a re-run after 2026-11-17T17:41:50Z is needed.");
  assert.match(sends, FLOOR_NOTE);
  for (const tail of ["past the", "and this read"]) {
    assert.ok(checks.includes(`GitHub answered HTTP $held with a Retry-After, which holds 'gh api $*' until $at, ${tail}`), `the ${tail} server-error hold is in the workflow`);
  }
  assert.doesNotMatch(SERVER_HOLD_LINE, FLOOR_NOTE, "a server error's Retry-After hold is not the floor");
});

test("a CI Status whose read wait could not outlast the floor has its failed jobs re-run once, recorded", async () => {
  assert.ok(floorNoted(BLOCKS));
  const { code, failedJobReruns, reruns, outputs } = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: floorStatus(BLOCKS_PASSED) })] });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [101]);
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-101-2-${sha(1)}`, "", ""]);
});

test("Mark Lanes at the floor beside a CI Status at the floor is a floor re-run; Mark Lanes failing otherwise is not", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const lanes = [201, 202, 203].map((id, i) => verifyRun(id, { created: `2026-10-19T19:3${i}:00Z` }));
  const withStatus = (notes) => markLanes(notes).map((job) => (job.name === "CI Status" ? { ...job, notes: BLOCKS_PASSED } : job));
  const floor = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: withStatus() }), ...lanes] });
  assert.deepEqual(floor.failedJobReruns, [101], "the floor re-run goes before the lane runs");
  assert.deepEqual(floor.reruns, [201, 202]);
  const said = log.mock.calls.map((c) => String(c.arguments[0]));
  assert.ok(said.some((l) => l.includes("run 101") && l.includes("failed only where the GITHUB_TOKEN hit its rate-limit floor")));
  log.mock.resetCalls();
  const real = await reconcile({ pulls: [pr(1)], runs: [failed(101, sha(1), { jobs: withStatus([failure("Process completed with exit code 1."), failure("ci-lanes is not a status this run may write.")]) }), ...lanes] });
  assert.deepEqual(real.failedJobReruns, [], "a Mark Lanes failure that is not the floor's waits behind the lane runs as a flake");
  assert.deepEqual(real.reruns, [201, 202, 203]);
  assert.ok(!log.mock.calls.some((c) => String(c.arguments[0]).includes("rate-limit floor")));
});

const POST_STEP = "Post a fail's notes, or find a pass's stale ones";
const VERDICT_STEPS = ["Set up job", "Check the kill switch", VERDICT_STOP_STEP, "Download the verdict", POST_STEP, "Name the deferred verdict", "Complete job"];
const floorVerdictJob = (id, failedStep, notes) => ({
  id,
  name: "Post Verify Notes",
  status: "completed",
  conclusion: "failure",
  notes,
  steps: VERDICT_STEPS.map((name, i) => ({
    name,
    number: i + 1,
    status: "completed",
    conclusion: name === failedStep ? "failure" : name === "Complete job" || (name !== VERDICT_STOP_STEP && i < VERDICT_STEPS.indexOf(failedStep)) ? "success" : "skipped",
  })),
});
const floorVerdictRun = (id, job, opts = {}) =>
  verdictRun(id, { jobs: [job, { id: job.id + 1, name: "Rerun CI Status", status: "completed", conclusion: "skipped", steps: [] }, { id: job.id + 2, name: "Dispatch", status: "completed", conclusion: "skipped", steps: [] }], ...opts });

test("a verdict post that failed only at the rate-limit floor is re-run once, as a stopped verdict is", async () => {
  const runs = [
    floorVerdictRun(401, floorVerdictJob(4100, POST_STEP, FLOOR["post-verify-notes-134151757838"])),
    floorVerdictRun(402, floorVerdictJob(4200, "Download the verdict", FLOOR["post-verify-notes-134152180441"])),
  ];
  const { code, failedJobReruns, reruns, outputs, calls } = await reconcile({ pulls: [], runs });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [401, 402]);
  assert.deepEqual(reruns, []);
  assert.equal(outputs.deferral, "true", "the re-run records its head for the dispatch tick, as a stopped verdict's does");
  assert.ok(calls.includes(`GET /repos/${REPO}/check-runs/4100/annotations?per_page=100`));
});

test("a verdict post that failed for any reason but the floor is settled, not re-run", async (t) => {
  t.mock.method(console, "log", () => {});
  const exit = failure("Process completed with exit code 1.");
  const notName = failure("run 44115072049 uploaded a verdict whose name no reader takes");
  const runs = [
    floorVerdictRun(401, floorVerdictJob(4100, POST_STEP, [exit, failure("verify-notes: the pull request is not a lanes App PR")])),
    floorVerdictRun(402, floorVerdictJob(4200, "Download the verdict", [...FLOOR["post-verify-notes-134152180441"], notName])),
    floorVerdictRun(403, floorVerdictJob(4300, "Download the verdict", [exit, notName])),
  ];
  const { code, calls, settled } = await reconcile({ pulls: [], runs, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.deepEqual(settled.runs.map((r) => r.id).sort(), [401, 402, 403]);
});

test("a floor-failed verdict post is not re-run at attempt 2, nor beside a second failed step or job", async () => {
  const notes = FLOOR["post-verify-notes-134151757838"];
  const twoSteps = floorVerdictJob(4200, POST_STEP, notes);
  twoSteps.steps.find((s) => s.name === "Name the deferred verdict").conclusion = "failure";
  const runs = [
    floorVerdictRun(401, floorVerdictJob(4100, POST_STEP, notes), { attempt: 2 }),
    floorVerdictRun(402, twoSteps),
    verdictRun(403, { jobs: [floorVerdictJob(4300, POST_STEP, notes), { id: 4301, name: "Dispatch", status: "completed", conclusion: "failure", steps: [] }] }),
  ];
  const { code, calls } = await reconcile({ pulls: [], runs });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
});

test("a floor-failed verdict post inside the floor waits for its reset, unsettled, and the pass writes no clean", async (t) => {
  t.mock.method(console, "log", () => {});
  const inside = resetAt(FLOOR_RECORDED["post-verify-notes-134151757838"], "2026-10-19T20:30:00Z");
  const { code, calls, outputs, settled } = await reconcile({ pulls: [], runs: [floorVerdictRun(401, floorVerdictJob(4100, POST_STEP, inside))], carry: null });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.deepEqual(settled.runs, []);
  assert.equal(outputs.clean, "");
});

const RECORDED = fixture("runs-floor-switch-2026-11-18.json");
const PASS_2150 = Date.parse("2026-11-18T21:50:38Z");
const INSIDE_FLOOR = Date.parse("2026-11-18T21:45:00Z");
const RATED_HEAD = "d785cebb57b2029929aa9358a83f13d7d5f76b5f";
const RATER_TIP = RECORDED["rater-44402781806"].run.head_sha;
const ratedPull = { ...pr(17222), head: { ...pr(17222).head, sha: RATED_HEAD } };
const ratedChecks = run(44402700001, RATED_HEAD, { conclusion: "success", created: "2026-11-18T21:25:00Z", updated: "2026-11-18T21:33:57Z" });
const raterRun = (opts = {}, jobs = RECORDED["rater-44402781806"].jobs) => ({ ...RECORDED["rater-44402781806"].run, head_repository: { full_name: REPO }, jobs, ...opts });

test("a merge-risk run stopped at the token's floor is recorded and re-run once, on the first pass past the reset its refusals name", async () => {
  const { code, reruns, failedJobReruns, outputs } = await reconcile({ pulls: [ratedPull], runs: [ratedChecks, raterRun()], now: PASS_2150 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [44402781806]);
  assert.deepEqual(failedJobReruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-44402781806-2-${RATER_TIP}`, "", ""]);
});

test("a merge-risk run stopped at the floor is not re-run before the pool resets, and the pass writes no clean", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const { code, calls, outputs } = await reconcile({ pulls: [ratedPull], runs: [ratedChecks, raterRun()], now: INSIDE_FLOOR });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.deepEqual(records(outputs), ["", "", ""]);
  assert.equal(outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => String(c.arguments[0]).includes("lane run 44402781806 (.github/workflows/pr-rate-merge-risk.yml) failed at the rate-limit floor; waiting for the rate-limit reset at 2026-11-18T21:46:49.000Z")));
});

test("a merge-risk run is never re-run at attempt 2, nor once its rating write started", async (t) => {
  t.mock.method(console, "log", () => {});
  const wrote = RECORDED["rater-44402781806"].jobs.map((job) =>
    job.name === "Rate Merge Risk Subscription" ? { ...job, steps: job.steps.map((s) => (s.name === RATE_WRITE_STEP ? { ...s, conclusion: "success" } : s)) } : job,
  );
  for (const runs of [[ratedChecks, raterRun({ run_attempt: 2 })], [ratedChecks, raterRun({}, wrote)]]) {
    const { code, calls } = await reconcile({ pulls: [ratedPull], runs, now: PASS_2150 });
    assert.equal(code, 0);
    assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  }
});

const SWITCHED_HEAD = "cd85e3c94ab27320461d4822006936e19fc96aa2";
const switchedPull = { ...pr(17282), head: { ...pr(17282).head, sha: SWITCHED_HEAD } };
const floorChecks = run(44403903762, SWITCHED_HEAD, { conclusion: "failure", created: "2026-11-18T21:40:32Z", updated: "2026-11-18T21:44:00Z", jobs: RECORDED["checks-44403903762-attempt-1"] });
const switchedReviews = (opts = {}) => [
  run(44403904742, SWITCHED_HEAD, { path: REVIEW, conclusion: "success", created: "2026-11-18T21:40:32Z", updated: "2026-11-18T21:40:47Z", jobs: RECORDED["review-44403904742"], ...opts }),
  run(44403904926, SWITCHED_HEAD, { path: SECURITY_REVIEW, conclusion: "success", created: "2026-11-18T21:40:32Z", updated: "2026-11-18T21:40:54Z", jobs: RECORDED["security-review-44403904926"], ...opts }),
];

test("a floor-failed checks run and both reviews a kill switch stopped on its head are re-run once, together, on the first pass past the reset", async () => {
  const { code, reruns, failedJobReruns, outputs } = await reconcile({ pulls: [switchedPull], runs: [floorChecks, ...switchedReviews()], now: PASS_2150 });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [44403903762]);
  assert.deepEqual(reruns, [44403904742, 44403904926]);
  assert.deepEqual(records(outputs), [
    `reconcile-rerun-44403903762-2-${SWITCHED_HEAD}`,
    `reconcile-rerun-44403904742-2-${SWITCHED_HEAD}`,
    `reconcile-rerun-44403904926-2-${SWITCHED_HEAD}`,
  ]);
});

test("with a re-run in flight, that floor and its two reviews need three places, so the set waits whole rather than send the floor alone", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const inFlight = run(110, sha(10), { status: "in_progress", attempt: 2 });
  const { code, calls, outputs } = await reconcile({ pulls: [pr(10), switchedPull], runs: [inFlight, floorChecks, ...switchedReviews()], now: PASS_2150 });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.equal(outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => String(c.arguments[0]) === "reconcile: #17282: deferred, only 2 of 3 re-run places left"));
});

test("at the 21:50 pass, a set short of places and uploads after an earlier set in the pass waits whole, and the merge-risk run still gets a place", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const otherFloor = failed(44403126378, sha(17280), { jobs: floorStatus(), created: "2026-11-18T21:36:00Z", updated: "2026-11-18T21:40:00Z" });
  const { code, reruns, failedJobReruns, outputs } = await reconcile({
    pulls: [pr(17280), ratedPull, switchedPull],
    runs: [otherFloor, floorChecks, ...switchedReviews(), ratedChecks, raterRun()],
    now: PASS_2150,
  });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [44403126378], "the floor does not go without its reviews");
  assert.deepEqual(reruns, [44402781806]);
  assert.deepEqual(records(outputs), [`reconcile-rerun-44403126378-2-${sha(17280)}`, `reconcile-rerun-44402781806-2-${RATER_TIP}`, ""]);
  assert.equal(outputs.clean, "", "the deferred set keeps the next tick");
  const said = log.mock.calls.map((c) => String(c.arguments[0]));
  assert.ok(said.includes("reconcile: #17282: deferred, no record upload left this pass"));
  assert.ok(!said.some((line) => line.includes("its stopped reviews deferred")));
});

test("a floor and its review that fit the places left but not the record uploads re-run the floor alone", async (t) => {
  const log = t.mock.method(console, "log", () => {});
  const when = { created: "2026-11-18T21:36:00Z", updated: "2026-11-18T21:40:00Z" };
  const { code, reruns, failedJobReruns, outputs } = await reconcile({
    pulls: [pr(1), switchedPull],
    runs: [gated(201, sha(1), when), gated(301, sha(1), { path: SECURITY_REVIEW, ...when }), floorChecks, switchedReviews()[0]],
    now: PASS_2150,
  });
  assert.equal(code, 0);
  assert.deepEqual(failedJobReruns, [201, 301, 44403903762]);
  assert.deepEqual(reruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-201-2-${sha(1)}`, `reconcile-rerun-301-2-${sha(1)}`, `reconcile-rerun-44403903762-2-${SWITCHED_HEAD}`]);
  assert.equal(outputs.clean, "");
  assert.ok(log.mock.calls.some((c) => String(c.arguments[0]) === "reconcile: #17282: its stopped reviews deferred, no record upload left this pass"));
});

test("that head waits inside the floor, and its reviews at attempt 2 are not re-run again", async (t) => {
  t.mock.method(console, "log", () => {});
  const inside = await reconcile({ pulls: [switchedPull], runs: [floorChecks, ...switchedReviews()], now: INSIDE_FLOOR });
  assert.deepEqual(inside.calls.filter((c) => c.startsWith("POST ")), []);
  const rerun = await reconcile({ pulls: [switchedPull], runs: [floorChecks, ...switchedReviews({ attempt: 2 })], now: PASS_2150 });
  assert.deepEqual(rerun.failedJobReruns, [44403903762]);
  assert.deepEqual(rerun.reruns, []);
});

test("a floor's reset is the latest real reset its refusals name, a guessed one only when none is real", () => {
  const checks = RECORDED["checks-44403903762-attempt-1"];
  const markLanesNotes = checks.find((j) => j.name === "Mark Lanes").notes;
  const statusNotes = checks.find((j) => j.name === "CI Status").notes;
  assert.equal(floorReset(markLanesNotes), Date.parse("2026-11-18T21:46:49Z"));
  assert.equal(floorReset(statusNotes), Date.parse("2026-11-18T22:46:10Z"), "CI Status named only the guard's guess");
  assert.equal(floorReset([...statusNotes, ...markLanesNotes]), Date.parse("2026-11-18T21:46:49Z"));
});

test("every workflow whose trigger check takes this workflow's record is a recorded lane", () => {
  const dir = new URL("../../workflows/", import.meta.url);
  const files = readdirSync(dir).filter((f) => f.endsWith(".yml"));
  const texts = new Map(files.map((f) => [f, readFileSync(new URL(f, dir), "utf8")]));
  const taking = new Set();
  for (const [f, text] of texts) {
    if (!/\n[ ]+reconciler-workflow: \.github\/workflows\/maintenance-reconcile-lost-runs\.yml\n/.test(text)) continue;
    const on = /\non:\n([\s\S]*?)\n\S/.exec(text)?.[1] ?? "";
    const triggers = [...on.matchAll(/^ {2}([a-z_]+):/gm)].map(([, t]) => t);
    if (triggers.length === 1 && triggers[0] === "workflow_call") {
      const callersOf = files.filter((caller) => texts.get(caller).includes(`uses: ./.github/workflows/${f}`));
      assert.ok(callersOf.length > 0, `${f} has a caller`);
      for (const caller of callersOf) taking.add(`.github/workflows/${caller}`);
    } else {
      taking.add(`.github/workflows/${f}`);
    }
  }
  assert.deepEqual([...taking].sort(), [...RECORDED_LANES.keys()].sort());
});

test("pr-rate-merge-risk still names its rate and write steps as the reconciler reads them, and takes its record, in every leg", () => {
  assert.deepEqual(RECORDED_LANES.get(RATER), { judge: RATE_STEP, write: RATE_WRITE_STEP });
  const callers = verifyLegs("pr-rate-merge-risk.yml").filter(({ body }) => /uses: \.\/\.github\/workflows\/pr-rate-merge-risk-leg\.yml/.test(body));
  assert.equal(callers.length, 3);
  const legs = verifyLegs("pr-rate-merge-risk-leg.yml");
  assert.equal(legs.length, 1);
  for (const { name, body } of legs) {
    const steps = legSteps(body);
    const names = steps.map((s) => s.match(/^ {6}- name: (.+)$/m)[1]);
    const rate = steps.findIndex((s) => /^ {8}id: rate$/m.test(s));
    assert.equal(names[rate], RATE_STEP, name);
    assert.equal(names[rate - 1], JUDGE_PREDECESSOR, name);
    const writes = steps.filter((s) => s.startsWith(`      - name: ${RATE_WRITE_STEP}\n`));
    assert.equal(writes.length, 1, name);
    assert.match(writes[0], /\n[ ]+if: \$\{\{ !cancelled\(\) && steps\.rate\.outcome == 'success' /, name);
    const trigger = steps.find((s) => s.startsWith("      - name: Check the trigger\n"));
    assert.match(trigger, /\n[ ]+reconciler-workflow: \.github\/workflows\/maintenance-reconcile-lost-runs\.yml\n/, name);
  }
});

const SWITCHED_RATINGS = fixture("runs-switch-stopped-rater-2026-11-18.json");
const PASS_2212 = Date.parse("2026-11-18T22:12:12Z");
const STOPPED_HEAD = "5de165ae079891c3c51b0580b502310b9d1ba703";
const stoppedPull = { ...pr(17276), head: { ...pr(17276).head, sha: STOPPED_HEAD } };
const stoppedChecks = run(44405002001, STOPPED_HEAD, { conclusion: "success", created: "2026-11-18T21:40:00Z", updated: "2026-11-18T21:46:59Z" });
const recordedRater = (key, opts = {}) => ({ ...SWITCHED_RATINGS[key].run, head_repository: { full_name: REPO }, jobs: SWITCHED_RATINGS[key].jobs, ...opts });

test("a merge-risk run the lanes kill switch stopped green is recorded and re-run once on the first pass after the switch lifts", async () => {
  const stopped = recordedRater("switch-stopped-44405002826");
  const { code, reruns, failedJobReruns, outputs } = await reconcile({ pulls: [stoppedPull], runs: [stoppedChecks, stopped], now: PASS_2212 });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [44405002826]);
  assert.deepEqual(failedJobReruns, []);
  assert.deepEqual(records(outputs), [`reconcile-rerun-44405002826-2-${stopped.head_sha}`, "", ""]);
});

test("a stopped merge-risk run is not read while the lanes kill switch is on, nor re-run at attempt 2", async (t) => {
  t.mock.method(console, "log", () => {});
  const on = await reconcile({ pulls: [stoppedPull], runs: [stoppedChecks, recordedRater("switch-stopped-44405002826")], now: PASS_2212, env: { KILL_SWITCH: "stop" } });
  assert.deepEqual(on.calls, [], "the switch stops the pass before any read");
  const again = await reconcile({ pulls: [stoppedPull], runs: [stoppedChecks, recordedRater("switch-stopped-44405002826", { run_attempt: 2 })], now: PASS_2212 });
  assert.deepEqual(again.calls.filter((c) => c.startsWith("POST ")), []);
});

test("a merge-risk run the switch stopped in the leg its key leg handed off to is re-run, not settled", async () => {
  const stopped = recordedRater("switch-stopped-44405002826");
  const [key, subscription, fallback] = stopped.jobs;
  const resolvedKey = { ...key, steps: key.steps.map((step) => (step.name === RATER_RESOLVE_STEP ? { ...step, conclusion: "success" } : step)) };
  const stoppedSubscription = { ...subscription, conclusion: "success", steps: key.steps };
  const handedOff = { ...stopped, jobs: [resolvedKey, stoppedSubscription, fallback] };
  const { code, reruns, settled } = await reconcile({ pulls: [stoppedPull], runs: [stoppedChecks, handedOff], now: PASS_2212, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [44405002826]);
  assert.deepEqual(settled.runs, []);
});

test("a merge-risk run whose resolver ran is not re-run and is settled, so its jobs are read once", async () => {
  const resolved = recordedRater("resolved-44405353994");
  const { code, calls, settled } = await reconcile({ pulls: [stoppedPull], runs: [stoppedChecks, resolved], now: PASS_2212, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(calls.filter((c) => c.startsWith("POST ")), []);
  assert.deepEqual(settled.runs, [{ id: 44405353994, reason: "" }]);
});

test("a merge-risk run with reusable-workflow job names and a handoff job is still re-run when the switch stops the handed-off leg", async () => {
  const stopped = recordedRater("switch-stopped-44405002826");
  const [key, subscription, fallback] = stopped.jobs;
  const resolvedKey = { ...key, name: `${key.name} / Rate Merge Risk`, steps: key.steps.map((step) => (step.name === RATER_RESOLVE_STEP ? { ...step, conclusion: "success" } : step)) };
  const handoffJob = {
    id: 9999999,
    name: "Rate Merge Risk Handoff",
    status: "completed",
    conclusion: "success",
    steps: [
      { number: 1, name: "Set up job", status: "completed", conclusion: "success" },
      { number: 2, name: "Check fallback token presence", status: "completed", conclusion: "success" },
      { number: 3, name: "Complete job", status: "completed", conclusion: "success" },
    ],
  };
  const stoppedSubscription = { ...subscription, name: `${subscription.name} / Rate Merge Risk`, conclusion: "success", steps: key.steps };
  const skippedFallback = { ...fallback, name: `${fallback.name} / Rate Merge Risk` };
  const handedOff = { ...stopped, jobs: [resolvedKey, handoffJob, stoppedSubscription, skippedFallback] };
  const { code, reruns, settled } = await reconcile({ pulls: [stoppedPull], runs: [stoppedChecks, handedOff], now: PASS_2212, carry: null });
  assert.equal(code, 0);
  assert.deepEqual(reruns, [44405002826]);
  assert.deepEqual(settled.runs, []);
});

test("pr-rate-merge-risk still gates its resolver on the kill-switch step the reconciler reads, in every leg", () => {
  const callers = verifyLegs("pr-rate-merge-risk.yml").filter(({ body }) => /uses: \.\/\.github\/workflows\/pr-rate-merge-risk-leg\.yml/.test(body));
  assert.equal(callers.length, 3);
  assert.deepEqual(callers.map(({ body }) => /^ {4}name: (.*)$/m.exec(body)?.[1]), RATER_LEGS);
  const legs = verifyLegs("pr-rate-merge-risk-leg.yml");
  assert.equal(legs.length, 1);
  for (const { name, body } of legs) {
    const steps = legSteps(body);
    const kill = steps.find((s) => s.startsWith(`      - name: ${RATER_SWITCH_STEP}\n`));
    assert.match(kill, /\n[ ]+id: kill\n/, name);
    const resolve = steps.find((s) => s.startsWith(`      - name: ${RATER_RESOLVE_STEP}\n`));
    assert.match(resolve, /\n[ ]+if: steps\.kill\.outputs\.proceed == 'true'\n/, name);
  }
});

test("the registry's review job names stop a kill-switched review exactly where the hand-kept /^(PR Review|pr-review)/ did", () => {
  assert.deepEqual(REVIEW_JOB_PREFIXES, ["PR Review", "pr-review", "PR Review Security", "pr-review-security"]);
  const handKept = /^(PR Review|pr-review)/;
  const gate = { name: "Check Kill Switch", conclusion: "success", steps: [{ name: REVIEW_STOP_STEP, conclusion: "success" }] };
  const names = ["PR Review", "pr-review", "PR Review / Publish Review", "PR Review Security", "PR Review Security / review-status", "pr-review-security", "Kill Switch", "Review", "Publish Review"];
  for (const name of names) {
    assert.equal(reviewStopped([gate, { name, conclusion: "success" }]), !handKept.test(name), `a ${name} job that ran`);
    assert.equal(reviewStopped([gate, { name, conclusion: "skipped" }]), true, `a ${name} job that skipped`);
  }
});
