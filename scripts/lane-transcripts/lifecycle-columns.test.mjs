// test-scope: scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { gzipSync } from "node:zlib";

import { activityOf, ghDeps, main, workCell } from "./lifecycle-columns.mjs";
import { sinkDir } from "./pull-fixtures.mjs";
import { ensureDir, writeRows } from "./store.mjs";

const SECRET = "synthetic-transcript-text-7f3a";
const REPO = "acme/widgets";
const OWN = { id: 1 };

function run(argv, { env = {}, deps } = {}) {
  let out = "";
  let err = "";
  const code = main(argv, env, deps, { out: (s) => (out += s), err: (s) => (err += s) });
  return { code, out, err };
}

const record = (fields) =>
  `lane-outcome ${JSON.stringify({ v: 1, lane: "upstream-apply-changelog", outcome: "success", credential: { secret: "PR_VERIFY_CLAUDE_CODE_OAUTH_TOKEN", kind: "oauth-token" }, ...fields })}`;
const laneRun = (id, minutes, repository = OWN) => ({
  id,
  check_suite_id: id * 10,
  run_started_at: "2026-11-25T00:00:00Z",
  updated_at: new Date(Date.parse("2026-11-25T00:00:00Z") + minutes * 60000).toISOString(),
  repository: OWN,
  head_repository: repository,
});

const CAPTURED = JSON.parse(
  readFileSync(path.join(import.meta.dirname, "lifecycle-columns.fixture.json"), "utf8"),
);

test("captured runs API answers and upstream-apply-changelog annotations: the gated run is passed over, the next run's three chunk records are summed, and their shared job's GitHub calls count once", () => {
  const deps = fakeGh({ repo: "melodic-software/claude-code-plugins", routes: CAPTURED });
  const result = run(
    [
      "work",
      "--repo",
      "melodic-software/claude-code-plugins",
      "--since",
      "2026-11-28",
      "--until",
      "2026-11-28",
      "--runs",
      "1",
    ],
    { deps },
  );
  assert.equal(result.code, 0, result.err);
  assert.ok(
    deps.calls.some((url) => url.includes("check-suites/124988822047/")),
    "the newest run, skipped before the model ran, is tried first",
  );
  assert.ok(
    !deps.calls.some((url) => url.includes("check-suites/124988441536/")),
    "reading stops at the first run with records",
  );
  assert.deepEqual(
    JSON.parse(result.out).tasks.map((t) => [t.key, t.cell]),
    [
      [
        "upstream-apply-changelog.yml",
        "1542 runs, median 9.2 min per run; per run, median of 1 read: 75 turns, 2.5 min in the model, 1909k tokens, 11 GitHub calls; claude-opus-5-5",
      ],
    ],
  );
});

test("records with distinct spanIds each count their GitHub calls; records with none count each", () => {
  const calls = (requests, spanId) => ({
    message: `upstream-apply-changelog completed. ${record({ turns: 1, githubCalls: { githubToken: { requests, graphql: 0, notModified: 0 } }, ...(spanId && { spanId }) })}`,
  });
  const routes = {
    ...ROUTES,
    "actions/workflows": {
      workflows: [{ path: ".github/workflows/upstream-apply-changelog.yml" }],
    },
    "actions/workflows/upstream-apply-changelog.yml/runs": {
      total_count: 1,
      workflow_runs: [laneRun(101, 1)],
    },
    "check-runs/11/annotations": [
      calls(4, "aaaaaaaaaaaaaaaa"),
      calls(4, "aaaaaaaaaaaaaaaa"),
      calls(3, "bbbbbbbbbbbbbbbb"),
      calls(2),
      calls(2),
    ],
  };
  const report = JSON.parse(
    run(["work", "--repo", REPO, "--until", "2026-11-28"], { deps: fakeGh({ routes }) }).out,
  );
  assert.equal(report.tasks[0].median.github_calls, 11);
});

const ROUTES = {
  "actions/workflows": {
    workflows: [
      { path: ".github/workflows/upstream-apply-changelog.yml" },
      { path: ".github/workflows/maintenance-delete-stale-branches.yml" },
      { path: "dynamic/pages/pages-build-deployment" },
    ],
  },
  "actions/workflows/maintenance-delete-stale-branches.yml/runs": {
    total_count: 3,
    workflow_runs: [laneRun(1, 2), laneRun(2, 10), laneRun(3, 4)],
  },
  "actions/workflows/upstream-apply-changelog.yml/runs": {
    total_count: 4,
    workflow_runs: [
      laneRun(104, 5),
      laneRun(101, 10),
      laneRun(102, 20),
      laneRun(103, 30, { id: 2 }),
    ],
  },
  "check-suites/1040/check-runs": { check_runs: [{ id: 41, output: { annotations_count: 0 } }] },
  "check-suites/1010/check-runs": {
    check_runs: [
      { id: 11, output: { annotations_count: 4 } },
      { id: 12, output: { annotations_count: 0 } },
    ],
  },
  "check-suites/1020/check-runs": { check_runs: [{ id: 21, output: { annotations_count: 1 } }] },
  "check-runs/11/annotations": [
    {
      message: `upstream-apply-changelog completed. ${record({ turns: 10, durationMs: 60000, costUsd: 1, usage: { input: 100, output: 200, cacheRead: 700, cacheCreation: 0 }, githubCalls: { githubToken: { requests: 5, graphql: 1, notModified: 0 } }, models: ["claude-opus-5-5"], runId: 101 })}`,
    },
    {
      message: `upstream-apply-changelog completed. ${record({ turns: 2, durationMs: 30000, costUsd: 0.5, models: ["claude-sonnet-5-5"] })}`,
    },
    { message: `upstream-apply-changelog completed. ${record({ turns: 500, runId: 999 })}` },
    { message: "Node.js 20 actions are deprecated." },
  ],
  "check-runs/21/annotations": [
    {
      message: `upstream-apply-changelog completed. ${record({ turns: 30, durationMs: 150000, costUsd: 2.5, usage: { input: 1000, output: 2000, cacheRead: 0, cacheCreation: 0 }, githubCalls: { githubToken: { requests: 10, graphql: 2, notModified: 4 } }, models: ["claude-opus-5-5"] })}`,
    },
  ],
};

const tableAnswer = (routes) => (route, page) => {
  if (!(route in routes)) throw Object.assign(new Error(`unexpected ${route}`), { status: 9 });
  const body = routes[route];
  return page === 1 ? body : Array.isArray(body) ? [] : {};
};

function fakeGh({
  repo = REPO,
  routes = ROUTES,
  answer = tableAnswer(routes),
  failWith,
  failing,
} = {}) {
  const calls = [];
  return {
    calls,
    gh([, url]) {
      calls.push(url);
      if (failWith) throw failWith;
      if (failing && url.includes(failing))
        throw Object.assign(new Error("HTTP 502"), { status: 1 });
      const route = url.replace(`repos/${repo}/`, "").replace(/\?.*$/, "");
      const page = Number(/[?&]page=(\d+)/.exec(url)[1]);
      return Buffer.from(JSON.stringify(answer(route, page)));
    },
  };
}

test("work sums each run's records per activity and reports the median run; a workflow with no record gets its run timing", () => {
  const deps = fakeGh();
  const result = run(["work", "--repo", REPO, "--until", "2026-11-28"], { deps });
  assert.equal(result.code, 0, result.err);
  const report = JSON.parse(result.out);
  assert.deepEqual(
    report.window,
    { since: "2026-11-22", until: "2026-11-28" },
    "the default window is the 7 days a transcript artifact is kept, ending on --until",
  );
  assert.ok(
    deps.calls.some((url) =>
      url.includes(
        "upstream-apply-changelog.yml/runs?status=completed&created=2026-11-22..2026-11-28",
      ),
    ),
    "the runs listing is filtered to the window",
  );
  assert.ok(
    !deps.calls.some((url) => url.includes("check-suites/1030")),
    "a fork's run is never read for records",
  );
  assert.deepEqual(
    report.tasks.map((t) => [t.key, t.cell]),
    [
      [
        "maintenance-delete-stale-branches.yml",
        "3 runs, median 4 min per run; no lane-outcome record (Actions runs API)",
      ],
      [
        "upstream-apply-changelog.yml",
        "4 runs, median 15 min per run; per run, median of 2 read: 21 turns, 2 min in the model, 2k tokens, 9 GitHub calls; claude-opus-5-5, claude-sonnet-5-5",
      ],
    ],
  );
  assert.equal(report.budget_exhausted, false);
});

test("with --runs 1, a gated run with no record is passed over and the next run with records is read, and no more", () => {
  const deps = fakeGh();
  const report = JSON.parse(
    run(["work", "--repo", REPO, "--until", "2026-11-28", "--runs", "1"], { deps }).out,
  );
  assert.ok(
    deps.calls.some((url) => url.includes("check-suites/1040/")),
    "the newest run is tried first",
  );
  assert.ok(
    !deps.calls.some((url) => url.includes("check-suites/1020/")),
    "reading stops once one run with records is read",
  );
  assert.match(
    report.tasks.find((t) => t.key === "upstream-apply-changelog.yml").cell,
    /median of 1 read: 12 turns/,
  );
});

function paginatedBody(route, page, gated) {
  if (route === "actions/workflows") {
    return page === 1
      ? { workflows: [{ path: ".github/workflows/upstream-apply-changelog.yml" }] }
      : { workflows: [] };
  }
  if (route === "actions/workflows/upstream-apply-changelog.yml/runs") {
    const workflowRuns = page === 1 ? gated : page === 2 ? [laneRun(101, 30)] : [];
    return { total_count: 101, workflow_runs: workflowRuns };
  }
  if (route.startsWith("check-suites/")) {
    return page === 1 ? (ROUTES[route] ?? { check_runs: [] }) : { check_runs: [] };
  }
  return page === 1 ? ROUTES[route] : [];
}

test("when the newest 100 runs hold no record, a larger --runs lists the next page and reads its runs; wall time stays on the newest 100", () => {
  const gated = Array.from({ length: 100 }, (_, i) => laneRun(200 + i, 1));
  const deps = fakeGh({ answer: (route, page) => paginatedBody(route, page, gated) });
  run(["work", "--repo", REPO, "--until", "2026-11-28", "--runs", "1"], { deps });
  assert.ok(
    !deps.calls.some(
      (url) => url.includes("upstream-apply-changelog.yml/runs?") && url.endsWith("page=2"),
    ),
    "no page is listed once enough runs are tried",
  );
  const report = JSON.parse(
    run(["work", "--repo", REPO, "--until", "2026-11-28", "--runs", "21"], { deps }).out,
  );
  assert.ok(
    deps.calls.some(
      (url) => url.includes("upstream-apply-changelog.yml/runs?") && url.endsWith("page=2"),
    ),
    "the second page of the window is listed",
  );
  assert.deepEqual(
    report.tasks.map((t) => t.cell),
    [
      "101 runs, median 1 min per run; per run, median of 1 read: 12 turns, 1.5 min in the model, 1k tokens, 6 GitHub calls; claude-opus-5-5, claude-sonnet-5-5",
    ],
  );
});

test("a run count at the runs API's 2500 cap is shown as a floor", () => {
  assert.equal(
    workCell({ runs_in_window: 2500, run_minutes: 1, runs_read: 0 }),
    "2500+ runs, median 1 min per run; no lane-outcome record (Actions runs API)",
  );
  assert.equal(
    workCell({ runs_in_window: 2499, run_minutes: 1, runs_read: 0 }),
    "2499 runs, median 1 min per run; no lane-outcome record (Actions runs API)",
  );
  assert.equal(
    workCell({ lane: true, runs_in_window: 9, run_minutes: 1, runs_read: 0 }),
    "9 runs, median 1 min per run; no lane-outcome record in the runs read (rerun `work` with a larger `--runs`)",
    "a lane workflow whose runs read held no record says so, not that it writes none",
  );
});

test("work stops at the call budget and keeps the workflows it finished", () => {
  const result = run(["work", "--repo", REPO, "--until", "2026-11-28", "--budget", "2"], {
    deps: fakeGh(),
  });
  assert.equal(result.code, 0);
  const report = JSON.parse(result.out);
  assert.equal(report.budget_exhausted, true);
  assert.equal(report.gh_calls, 2);
  assert.deepEqual(
    report.tasks.map((t) => t.key),
    ["maintenance-delete-stale-branches.yml"],
  );
  assert.match(result.err, /gh call budget of 2/);
});

test("a run whose check runs fail to read is left out, named on stderr, and the rest is still read", () => {
  const result = run(["work", "--repo", REPO, "--until", "2026-11-28"], {
    deps: fakeGh({ failing: "check-suites/1020/" }),
  });
  assert.equal(result.code, 0);
  const report = JSON.parse(result.out);
  assert.equal(report.fetch_failed, 1);
  assert.equal(
    report.tasks.find((t) => t.key === "upstream-apply-changelog.yml").cell,
    "4 runs, median 15 min per run; per run, median of 1 read: 12 turns, 1.5 min in the model, 1k tokens, 6 GitHub calls; claude-opus-5-5, claude-sonnet-5-5",
  );
  assert.match(result.err, /check-suites\/1020\/check-runs: gh exited 1/);
});

test("work stops at the first rate limit and exits 1", () => {
  const deps = fakeGh({
    failWith: Object.assign(new Error("gh failed"), {
      status: 1,
      stderr: "API rate limit exceeded for user",
    }),
  });
  const result = run(["work", "--repo", REPO], { deps });
  assert.equal(result.code, 1);
  assert.equal(deps.calls.length, 1);
  assert.match(result.err, /rate-limited/);
});

test("a leg's job id names its activity without the leg, attempt or chunk suffix", () => {
  for (const [jobId, activity] of [
    ["address-feedback-subscription", "address-feedback"],
    ["fix-ci-rung-up-fallback", "fix-ci"],
    ["check-intent-12", "check-intent"],
    ["assess-units-c3", "assess-units"],
    ["code-review-key-chunks", "code-review"],
    ["adjudicate-feedback-1", "adjudicate-feedback"],
    ["find-candidates-fallback", "find-candidates"],
  ]) {
    assert.equal(activityOf(jobId), activity, jobId);
  }
});

function sinkWithTranscripts() {
  const sink = sinkDir();
  ensureDir(sink);
  const store = (rel, messages) => {
    mkdirSync(path.dirname(path.join(sink, rel)), { recursive: true });
    writeFileSync(path.join(sink, rel), gzipSync(Buffer.from(JSON.stringify(messages))));
    return rel;
  };
  const tool = (name, input) => ({ type: "tool_use", id: "t", name, input });
  const said = (...content) => ({ type: "assistant", message: { content } });
  writeRows(sink, [
    {
      lane: "pr-unblock",
      job_id: "address-feedback-subscription",
      date: "2026-11-25",
      transcript: store(
        "transcripts/2026-11-25/pr-unblock/1-1-address-feedback-subscription.json.gz",
        [
          { type: "system", subtype: "init", skills: ["unused:skill"] },
          said(
            { type: "text", text: SECRET },
            tool("Skill", { skill: "source-control:pull-request", args: SECRET }),
            tool("Agent", { subagent_type: "review:code-reviewer", prompt: SECRET }),
          ),
          said(tool("Skill", { skill: `${SECRET} spoken\nas a name` })),
          { type: "user", message: { content: [{ type: "tool_result", content: SECRET }] } },
        ],
      ),
    },
    {
      lane: "pr-unblock",
      job_id: "address-feedback",
      date: "2026-11-26",
      transcript: store("transcripts/2026-11-26/pr-unblock/2-1-address-feedback.json.gz", [
        said(
          tool("Skill", { skill: "source-control:pull-request" }),
          tool("Task", { prompt: SECRET }),
          tool("Bash", { command: SECRET }),
        ),
      ]),
    },
    {
      lane: "pr-unblock",
      job_id: "address-feedback-fallback",
      date: "2026-11-26",
      transcript: null,
    },
    {
      lane: "pr-verify",
      job_id: "check-intent-2",
      date: "2026-11-10",
      transcript: store("transcripts/2026-11-10/pr-verify/3-1-check-intent-2.json.gz", [
        said(tool("Skill", { skill: "outside:window" })),
      ]),
    },
    {
      lane: "on-scan-architecture",
      job_id: "find-candidates",
      date: "2026-11-27",
      transcript: store("transcripts/2026-11-27/on-scan-architecture/4-1-find-candidates.json.gz", [
        said({ type: "text", text: SECRET }),
      ]),
    },
  ]);
  return sink;
}

test("skills counts skill and subagent names per activity in the window, and prints no transcript text", () => {
  const sink = sinkWithTranscripts();
  const result = run(["skills", "--sink", sink, "--until", "2026-11-28"]);
  assert.equal(result.code, 0, result.err);
  assert.ok(!result.out.includes(SECRET), "no transcript text reaches the output");
  assert.ok(!result.out.includes(sink), "no sink path reaches the output");
  assert.deepEqual(JSON.parse(result.out), {
    window: { since: "2026-11-22", until: "2026-11-28" },
    tasks: [
      {
        key: "on-scan-architecture.yml find-candidates",
        transcripts: 1,
        pruned: 0,
        unreadable: 0,
        skills: {},
        subagents: {},
        cell: "1 transcript: no skill or subagent call",
      },
      {
        key: "pr-unblock.yml address-feedback",
        transcripts: 2,
        pruned: 1,
        unreadable: 0,
        skills: { "source-control:pull-request": 2, "(unnamed)": 1 },
        subagents: { "general-purpose": 1, "review:code-reviewer": 1 },
        cell: "2 transcripts: skills source-control:pull-request ×2, (unnamed) ×1; subagents general-purpose ×1, review:code-reviewer ×1",
      },
    ],
  });
});

test("skills refuses to run in CI, and runs outside it", () => {
  const sink = sinkWithTranscripts();
  for (const env of [{ CI: "true" }, { GITHUB_ACTIONS: "true" }]) {
    const refused = run(["skills", "--sink", sink], { env });
    assert.equal(refused.code, 2, JSON.stringify(env));
    assert.equal(refused.out, "");
    assert.match(refused.err, /never in CI/);
  }
  assert.equal(run(["skills", "--sink", sink], { env: {} }).code, 0);
});

test("a missing or relative sink, an unknown flag or a reversed window is a usage error", () => {
  assert.equal(run(["skills"]).code, 2);
  assert.equal(run(["skills", "--sink", "relative"]).code, 2);
  assert.equal(run(["work", "--sink", "/tmp/x"]).code, 2);
  assert.equal(run(["work", "--since", "2026-11-28", "--until", "2026-11-01"]).code, 2);
  assert.equal(run(["decrypt"]).code, 2);
  assert.match(run(["toString", "--x", "y"]).err, /^usage: /);
});

test("gh calls spawn LANE_TRANSCRIPTS_GH when it is set, else gh", () => {
  const spawned = [];
  const exec = (file, args) => (spawned.push([file, ...args]), Buffer.from("{}"));
  ghDeps({ LANE_TRANSCRIPTS_GH: "/opt/ghx" }, exec).gh(["api", "rate_limit"]);
  ghDeps({}, exec).gh(["api", "rate_limit"]);
  assert.deepEqual(spawned, [
    ["/opt/ghx", "api", "rate_limit"],
    ["gh", "api", "rate_limit"],
  ]);
});
