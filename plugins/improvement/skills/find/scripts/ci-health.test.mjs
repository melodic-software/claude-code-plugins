import assert from "node:assert/strict";
import { chmodSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { analyzeContainerStatic, analyzeWorkflowStatic, buildDateWindows, parseArgs, runCiHealth } from "./ci-health.mjs";
import { runReadOnlyCmd, runReadOnlyCmdAsync } from "./stage1-lib.mjs";
import { assertValidCandidateHandoff, createFixtureDir, scriptRunner, snapshotTree } from "./stage1-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const HERE = dirname(fileURLToPath(import.meta.url));
const SCRIPT = fileURLToPath(new URL("./ci-health.mjs", import.meta.url));
const CAPTURED_RUNS_FIXTURE_PATH = join(HERE, "fixtures", "github-actions-workflow-runs.json");
const CAPTURED_RUNS_FIXTURE = JSON.parse(readFileSync(CAPTURED_RUNS_FIXTURE_PATH, "utf8"));

const runCli = scriptRunner(SCRIPT);

function buildCapturedRun(overrides) {
  return {
    ...structuredClone(CAPTURED_RUNS_FIXTURE.workflow_runs[0]),
    ...overrides,
  };
}

function buildCapturedResponse(runs, totalCount = runs.length) {
  return {
    ...structuredClone(CAPTURED_RUNS_FIXTURE),
    total_count: totalCount,
    workflow_runs: runs,
  };
}

const NOW = "2026-07-28T12:00:00Z";
const WORKFLOW_PATH = ".github/workflows/ci.yml";
const WORKFLOW = [
  "name: CI",
  "on:",
  "  push:",
  "    paths-ignore: ['**.md']",
  "jobs:",
  "  test:",
  "    runs-on: ubuntu-latest",
  "    steps:",
  "      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683",
].join("\n");

function completedRun(overrides) {
  return buildCapturedRun({
    name: "CI",
    workflow_id: 200001,
    event: "push",
    status: "completed",
    conclusion: "success",
    run_attempt: 1,
    ...overrides,
  });
}

function githubFixture(prefix, origin = "https://github.com/example-org/example-repo.git") {
  const fx = createFixtureDir(prefix);
  fx.git(["init", "-q", "-b", "main"]);
  fx.git(["remote", "add", "origin", origin]);
  return fx;
}

const ghPayload = (payload) => ({ status: 0, stdout: JSON.stringify(payload), stderr: "" });
const ghFailure = (stderr) => ({ status: 1, stdout: "", stderr });

const byWindow = (payloads) => (endpoint) => {
  const range = Object.keys(payloads).find((window) => endpoint.includes(window));
  return ghPayload(range ? payloads[range] : buildCapturedResponse([], 0));
};

async function runAtNow(fx, api, ...extraArgs) {
  const env = await runCiHealth(parseArgs(["--repo", fx.dir, "--json", "--unattended", "--now", NOW, ...extraArgs]), {
    runCmd: (bin, args) => {
      if (bin === "gh" && args[0] === "--version") return { status: 0, stdout: "gh 2.60.0\n", stderr: "" };
      if (bin === "gh" && args[0] === "auth") return { status: 0, stdout: "Logged in\n", stderr: "" };
      if (bin === "gh" && args[0] === "api") return api(args[1]);
      throw new Error(`unexpected ${bin} ${args.join(" ")}`);
    },
  });
  assertValidCandidateHandoff(env);
  return env;
}

function runJson(args, extraEnv) {
  const res = runCli([...args, "--json", "--unattended"], extraEnv);
  assert.equal(res.status, 0, res.stderr);
  const env = JSON.parse(res.stdout);
  assertValidCandidateHandoff(env);
  return env;
}

test("buildDateWindows builds bounded 7-day UTC ISO date windows covering 28 days", () => {
  const windows = buildDateWindows(Date.parse("2026-07-28T12:00:00Z"), 28, 7);
  assert.equal(windows.length, 4);
  assert.deepEqual(
    windows.map((w) => w.range),
    [
      "2026-07-01..2026-07-07",
      "2026-07-08..2026-07-14",
      "2026-07-15..2026-07-21",
      "2026-07-22..2026-07-28",
    ],
  );
});

test("ci-health exits 0 with status=gap when not a git repo and no CI files exist", () => {
  const fx = createFixtureDir("ci-health-gap-");
  try {
    fx.write("README.md", "# empty project\n");
    const before = snapshotTree(fx.dir);
    const startedMs = performance.now();
    const env = runJson(["--repo", fx.dir]);
    const elapsedMs = performance.now() - startedMs;
    assert.ok(elapsedMs < 5000, `ci-health CLI must complete in < 5s (took ${Math.round(elapsedMs)}ms)`);
    assert.ok(env.elapsed_ms < 5000, `ci-health envelope elapsed_ms must be < 5000 (got ${env.elapsed_ms})`);
    assert.equal(env.status, "gap");
    assert.equal(env.candidates.length, 0);
    assert.ok(env.gaps.some((g) => g.code === "not-a-repository"));
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("ci-health records non-github-forge gap on non-GitHub remotes", () => {
  const fx = githubFixture("ci-health-gitlab-", "https://gitlab.example.com/team/service.git");
  try {
    const env = runJson(["--repo", fx.dir]);
    assert.equal(env.status, "gap");
    assert.equal(env.repo, "gitlab.example.com/team/service");
    assert.ok(env.gaps.some((g) => g.code === "non-github-forge"));
  } finally {
    fx.cleanup();
  }
});

test("ci-health detects unpinned workflow actions, container images, doc-only triggers, and cache issues with missing gh gap", async () => {
  const fx = githubFixture("ci-health-static-", "https://github.com/acme/widget.git");
  try {
    fx.write("README.md", "# Widget\n");
    fx.write("package-lock.json", "{}\n");
    fx.write(
      ".github/workflows/ci.yml",
      [
        "name: CI",
        "on:",
        "  push:",
        "    branches: [main]",
        "  pull_request:",
        "jobs:",
        "  test:",
        "    runs-on: ubuntu-latest",
        "    container:",
        "      image: node:latest",
        "    steps:",
        "      - uses: actions/checkout@main",
        "      - uses: actions/setup-node@v4",
        "        with:",
        "          node-version: 22",
        "      - uses: actions/cache@v4",
        "        with:",
        "          path: ~/.cache/custom",
        "          key: static-cache-key",
      ].join("\n"),
    );
    fx.write(
      ".github/workflows/docs.yml",
      [
        "name: Docs Check",
        "on: [push, pull_request]",
        "jobs:",
        "  lint:",
        "    runs-on: ubuntu-latest",
        "    steps:",
        "      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683",
      ].join("\n"),
    );
    fx.write(
      "Dockerfile",
      [
        "FROM node:latest AS builder",
        "FROM builder AS app",
        "FROM scratch",
        "FROM alpine",
      ].join("\n"),
    );

    const before = snapshotTree(fx.dir);
    const env = await runCiHealth(parseArgs(["--repo", fx.dir, "--json", "--unattended"]), {
      runCmd: (bin) => {
        if (bin === "gh") return { status: null, error: new Error("ENOENT"), stdout: "", stderr: "" };
        throw new Error(`unexpected bin ${bin}`);
      },
    });
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "partial");
    assert.equal(env.repo, "github.com/acme/widget");
    assert.ok(env.gaps.some((g) => g.code === "tool-missing" && g.surface === "gh"));

    const authEnv = await runCiHealth(parseArgs(["--repo", fx.dir, "--json", "--unattended"]), {
      runCmd: (bin, args) => {
        if (bin === "gh" && args[0] === "--version") return { status: 0, stdout: "gh 2.60.0\n", stderr: "" };
        if (bin === "gh" && args[0] === "auth") return { status: 1, stdout: "", stderr: "not logged in\n" };
        throw new Error(`unexpected ${bin} ${args.join(" ")}`);
      },
    });
    assertValidCandidateHandoff(authEnv);
    assert.equal(authEnv.status, "partial");
    assert.ok(authEnv.gaps.some((g) => g.code === "auth-missing" && g.surface === "gh"));

    const ids = new Set(env.candidates.map((c) => c.id));
    assert.ok(ids.has("ci-health:unpinned-tags:.github/workflows/ci.yml"));
    assert.ok(ids.has("ci-health:doc-only-trigger:.github/workflows/ci.yml"));
    assert.ok(!ids.has("ci-health:doc-only-trigger:.github/workflows/docs.yml"), "docs workflow must not be flagged");
    assert.ok(ids.has("ci-health:cache-config:.github/workflows/ci.yml"));
    assert.ok(ids.has("ci-health:unpinned-image:Dockerfile"));

    const dockerCand = env.candidates.find((c) => c.id === "ci-health:unpinned-image:Dockerfile");
    assert.equal(dockerCand.metrics.unpinned_count, 2, "must ignore FROM builder alias and FROM scratch");
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("ci-health queries bounded created date windows using captured workflow_runs payloads without /timing", () => {
  const fx = githubFixture("ci-health-forge-", "git@github.com:example-org/example-repo.git");
  try {
    fx.write(WORKFLOW_PATH, WORKFLOW);

    const w1Payload = buildCapturedResponse([
      completedRun({
        id: 1001,
        head_sha: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
        run_started_at: "2026-07-02T00:00:00Z",
        updated_at: "2026-07-02T00:02:00Z",
      }),
      completedRun({
        id: 1002,
        conclusion: "failure",
        run_attempt: 2,
        head_sha: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        run_started_at: "2026-07-03T00:00:00Z",
        updated_at: "2026-07-03T00:02:00Z",
      }),
    ]);

    const w4Payload = buildCapturedResponse([
      completedRun({
        id: 1003,
        conclusion: "failure",
        head_sha: "cccccccccccccccccccccccccccccccccccccccc",
        run_started_at: "2026-07-23T00:00:00Z",
        updated_at: "2026-07-23T00:05:00Z",
      }),
      completedRun({
        id: 1004,
        run_attempt: 2,
        head_sha: "cccccccccccccccccccccccccccccccccccccccc",
        run_started_at: "2026-07-23T00:10:00Z",
        updated_at: "2026-07-23T00:15:00Z",
      }),
      completedRun({
        id: 1005,
        head_sha: "dddddddddddddddddddddddddddddddddddddddd",
        run_started_at: "2026-07-25T00:00:00Z",
        updated_at: "2026-07-25T00:05:00Z",
      }),
    ]);

    const emptyPayload = buildCapturedResponse([], 0);
    const logFile = join(fx.dir, ".gh-calls.log");
    const mockGh = fx.write(
      ".mock-bin/gh",
      `#!/usr/bin/env node
const fs = require("node:fs");
const args = process.argv.slice(2);
fs.appendFileSync(${JSON.stringify(logFile)}, args.join(" ") + "\\n");
if (args[0] === "--version") { console.log("gh version 2.60.0"); process.exit(0); }
if (args[0] === "auth" && args[1] === "status") { console.log("Logged in"); process.exit(0); }
if (args[0] === "api") {
  const url = args[1] || "";
  if (url.includes("2026-07-01..2026-07-07")) { console.log(${JSON.stringify(JSON.stringify(w1Payload))}); process.exit(0); }
  if (url.includes("2026-07-22..2026-07-28")) { console.log(${JSON.stringify(JSON.stringify(w4Payload))}); process.exit(0); }
  console.log(${JSON.stringify(JSON.stringify(emptyPayload))});
  process.exit(0);
}
process.exit(1);
`,
    );
    chmodSync(mockGh, 0o755);

    const env = runJson(["--repo", fx.dir, "--now", NOW], { PATH: `${dirname(mockGh)}:${process.env.PATH}` });
    assert.equal(env.status, "ok");

    const calls = readFileSync(logFile, "utf8").trim().split("\n");
    assert.ok(!calls.some((c) => c.includes("/timing")), "must NEVER call /timing endpoint");
    const apiCalls = calls.filter((c) => c.startsWith("api "));
    assert.ok(apiCalls.every((c) => /created=\d{4}-\d{2}-\d{2}\.\.\d{4}-\d{2}-\d{2}/.test(c)));
    const windowsQueried = new Set(apiCalls.map((c) => /created=([^&\s]+)/.exec(c)[1]));
    assert.equal(windowsQueried.size, 4, "must query 4 bounded weekly created windows");
    assert.equal(apiCalls.length, 12, "each window is read up to the 3-page cap");

    const failCand = env.candidates.find((c) => c.id === "ci-health:failure-ratio");
    assert.ok(failCand, "expected failure-ratio candidate");
    assert.equal(failCand.rung, 2);
    assert.equal(failCand.metrics.failed_runs, 2);
    assert.equal(failCand.metrics.completed_runs, 5);

    const retryCand = env.candidates.find((c) => c.id === "ci-health:retry-rate");
    assert.ok(retryCand, "expected retry-rate candidate");
    assert.equal(retryCand.metrics.run_attempt_gt_1, 2);
    assert.equal(retryCand.metrics.unchanged_sha_reruns, 1);

    const durCand = env.candidates.find((c) => c.id === "ci-health:duration-trend");
    assert.ok(durCand, "expected duration-trend candidate");
    assert.equal(durCand.metrics.first_median_sec, 120);
    assert.equal(durCand.metrics.last_median_sec, 300);
  } finally {
    fx.cleanup();
  }
});

test("ci-health does not flag healthy first-attempt runs across push, pull_request, and schedule on the same SHA as retries", async () => {
  const fx = githubFixture("ci-health-events-");
  try {
    fx.write(WORKFLOW_PATH, WORKFLOW);

    const sameSha = "1111111111111111111111111111111111111111";
    const healthyRuns = buildCapturedResponse([
      completedRun({
        id: 2001,
        head_sha: sameSha,
        run_started_at: "2026-07-24T00:00:00Z",
        updated_at: "2026-07-24T00:02:00Z",
      }),
      completedRun({
        id: 2002,
        event: "pull_request",
        head_sha: sameSha,
        run_started_at: "2026-07-24T01:00:00Z",
        updated_at: "2026-07-24T01:02:00Z",
      }),
      completedRun({
        id: 2003,
        event: "schedule",
        head_sha: sameSha,
        run_started_at: "2026-07-25T00:00:00Z",
        updated_at: "2026-07-25T00:02:00Z",
      }),
      completedRun({
        id: 2004,
        event: "schedule",
        head_sha: sameSha,
        run_started_at: "2026-07-26T00:00:00Z",
        updated_at: "2026-07-26T00:02:00Z",
      }),
    ]);

    const env = await runAtNow(fx, byWindow({ "2026-07-22..2026-07-28": healthyRuns }));
    assert.equal(env.status, "ok");
    assert.equal(
      env.candidates.filter((c) => c.id === "ci-health:retry-rate").length,
      0,
      "distinct push/pull_request/schedule first-attempt runs on same SHA must not produce retry candidates",
    );
  } finally {
    fx.cleanup();
  }
});

test("ci-health emits file-limit-reached gap and status=partial when repo walk truncates", () => {
  const fx = createFixtureDir("ci-health-trunc-");
  try {
    fx.write("Dockerfile", "FROM node:22-alpine\n");
    fx.write("a.txt", "1\n");
    fx.write("b.txt", "2\n");
    fx.write("c.txt", "3\n");
    fx.write("d.txt", "4\n");
    const env = runJson(["--repo", fx.dir, "--max-files", "2"]);
    assert.equal(env.status, "partial");
    assert.ok(env.gaps.some((g) => g.code === "file-limit-reached"));
  } finally {
    fx.cleanup();
  }
});

test("ci-health does not flag repeated first-attempt issue_comment or workflow_dispatch runs on the same SHA as retries", async () => {
  const fx = githubFixture("ci-health-multi-event-");
  try {
    fx.write(WORKFLOW_PATH, WORKFLOW);

    const sameSha = "2222222222222222222222222222222222222222";
    const runs = buildCapturedResponse([
      completedRun({
        id: 3001,
        event: "issue_comment",
        head_sha: sameSha,
        run_started_at: "2026-07-24T00:00:00Z",
        updated_at: "2026-07-24T00:02:00Z",
      }),
      completedRun({
        id: 3002,
        event: "issue_comment",
        head_sha: sameSha,
        run_started_at: "2026-07-24T01:00:00Z",
        updated_at: "2026-07-24T01:02:00Z",
      }),
      completedRun({
        id: 3003,
        event: "workflow_dispatch",
        head_sha: sameSha,
        run_started_at: "2026-07-25T00:00:00Z",
        updated_at: "2026-07-25T00:02:00Z",
      }),
      completedRun({
        id: 3004,
        event: "workflow_dispatch",
        head_sha: sameSha,
        run_started_at: "2026-07-25T02:00:00Z",
        updated_at: "2026-07-25T02:02:00Z",
      }),
    ]);

    const env = await runAtNow(fx, byWindow({ "2026-07-22..2026-07-28": runs }));
    assert.equal(env.candidates.filter((c) => c.id === "ci-health:retry-rate").length, 0);
  } finally {
    fx.cleanup();
  }
});

test("ci-health emits slow-duration without duration-trend grew wording when median falls from 1200s to 650s", async () => {
  const fx = githubFixture("ci-health-falling-slow-");
  try {
    fx.write(WORKFLOW_PATH, WORKFLOW);

    const w1 = buildCapturedResponse([
      completedRun({
        id: 4001,
        head_sha: "3333333333333333333333333333333333333333",
        run_started_at: "2026-07-02T00:00:00Z",
        updated_at: "2026-07-02T00:20:00Z",
      }),
    ]);
    const w4 = buildCapturedResponse([
      completedRun({
        id: 4002,
        head_sha: "4444444444444444444444444444444444444444",
        run_started_at: "2026-07-25T00:00:00Z",
        updated_at: "2026-07-25T00:10:50Z",
      }),
    ]);

    const env = await runAtNow(fx, byWindow({ "2026-07-01..2026-07-07": w1, "2026-07-22..2026-07-28": w4 }));
    assert.equal(env.candidates.filter((c) => c.id === "ci-health:duration-trend").length, 0);
    const slow = env.candidates.find((c) => c.id === "ci-health:slow-duration");
    assert.ok(slow, "expected ci-health:slow-duration candidate");
    assert.equal(slow.metrics.last_median_sec, 650);
    assert.doesNotMatch(slow.summary, /\bgrew\b/i);
  } finally {
    fx.cleanup();
  }
});

test("ci-health does not flag branch push and tag push on the same SHA as retries", async () => {
  const fx = githubFixture("ci-health-ref-push-");
  try {
    fx.write(WORKFLOW_PATH, WORKFLOW);

    const sameSha = "5555555555555555555555555555555555555555";
    const runs = buildCapturedResponse([
      completedRun({
        id: 5001,
        head_branch: "main",
        head_sha: sameSha,
        run_started_at: "2026-07-24T00:00:00Z",
        updated_at: "2026-07-24T00:02:00Z",
      }),
      completedRun({
        id: 5002,
        head_branch: "v1.2.0",
        head_sha: sameSha,
        run_started_at: "2026-07-24T00:05:00Z",
        updated_at: "2026-07-24T00:07:00Z",
      }),
      completedRun({
        id: 5003,
        head_branch: "release-branch",
        head_sha: sameSha,
        run_started_at: "2026-07-24T00:10:00Z",
        updated_at: "2026-07-24T00:12:00Z",
      }),
    ]);

    const env = await runAtNow(fx, byWindow({ "2026-07-22..2026-07-28": runs }));
    assert.equal(env.candidates.filter((c) => c.id === "ci-health:retry-rate").length, 0);
  } finally {
    fx.cleanup();
  }
});

test("ci-health rejects unknown flags and missing --repo with non-zero exit and no stdout envelope", () => {
  const badFlag = runCli(["--not-a-flag"]);
  assert.notEqual(badFlag.status, 0);
  assert.equal(badFlag.stdout, "");

  const badRepo = runCli(["--repo", "/nonexistent-path-ci-health-xyz", "--json"]);
  assert.notEqual(badRepo.status, 0);
  assert.equal(badRepo.stdout, "");
});

test("runReadOnlyCmd merges caller env without dropping process.env or GIT_TERMINAL_PROMPT=0", () => {
  const res = runReadOnlyCmd(
    process.execPath,
    ["-e", "process.stdout.write(JSON.stringify({ prompt: process.env.GIT_TERMINAL_PROMPT, extra: process.env.STAGE1_EXTRA_VAR, pathPresent: Boolean(process.env.PATH) }))"],
    { env: { STAGE1_EXTRA_VAR: "merged-value" } },
  );
  assert.equal(res.status, 0, res.stderr);
  const parsed = JSON.parse(res.stdout);
  assert.equal(parsed.prompt, "0");
  assert.equal(parsed.extra, "merged-value");
  assert.equal(parsed.pathPresent, true);
});

test("ci-health reads every window page in one concurrent round and keeps only pages up to the last full one", async () => {
  const fx = githubFixture("ci-health-concurrent-");
  try {
    const fullPage = buildCapturedResponse(
      Array.from({ length: 100 }, (_, i) => buildCapturedRun({ id: i + 1, head_sha: `sha-${i}` })),
      250,
    );
    const emptyPayload = buildCapturedResponse([], 0);
    const quietPage = buildCapturedResponse([buildCapturedRun({ id: 9001, head_sha: "quiet" })], 1);
    const requested = [];
    let inFlight = 0;
    let maxInFlight = 0;

    const env = await runAtNow(fx, async (endpoint) => {
      requested.push(endpoint);
      inFlight += 1;
      maxInFlight = Math.max(maxInFlight, inFlight);
      await new Promise((resolve) => setTimeout(resolve, 10));
      inFlight -= 1;
      const page = new URL(endpoint, "https://x/").searchParams.get("page");
      if (endpoint.includes("2026-07-22..2026-07-28")) {
        return ghPayload(fullPage);
      }
      if (endpoint.includes("2026-07-15..2026-07-21")) {
        if (page === "1") return ghPayload(quietPage);
        return ghFailure("HTTP 502\n");
      }
      return ghPayload(emptyPayload);
    });
    assert.equal(requested.length, 14, "four windows times the three-page cap, plus one retry for each failed page");
    assert.equal(maxInFlight, 12, "every page request is in flight at once");
    assert.ok(
      requested.every((e) => new URL(e, "https://x/").searchParams.get("exclude_pull_requests") === "true"),
    );
    assert.ok(
      !env.gaps.some((g) => g.code === "forge-query-failed"),
      "a failed page after a window's last full page is discarded, not reported",
    );
    assert.ok(!env.gaps.some((g) => g.code === "window-truncated"), "300 runs read cover the 250 total");
  } finally {
    fx.cleanup();
  }
});

test("ci-health keeps at most 12 page requests in flight when the options produce many windows", async () => {
  const fx = githubFixture("ci-health-pool-");
  try {
    const emptyPayload = buildCapturedResponse([], 0);
    let requests = 0;
    let inFlight = 0;
    let maxInFlight = 0;

    const env = await runAtNow(fx, async () => {
      requests += 1;
      inFlight += 1;
      maxInFlight = Math.max(maxInFlight, inFlight);
      await new Promise((resolve) => setTimeout(resolve, 2));
      inFlight -= 1;
      return ghPayload(emptyPayload);
    }, "--window-days", "30", "--bucket-days", "1");
    assert.equal(requests, 90, "30 one-day windows times the three-page cap");
    assert.equal(maxInFlight, 12);
  } finally {
    fx.cleanup();
  }
});

test("ci-health retries a page once after an HTTP 5xx or a network error and keeps the run history", async () => {
  const fx = githubFixture("ci-health-retry-");
  try {
    const page = buildCapturedResponse([buildCapturedRun({ id: 1, head_sha: "a" })], 1);
    const attempts = new Map();

    const env = await runAtNow(fx, (endpoint) => {
      const n = (attempts.get(endpoint) ?? 0) + 1;
      attempts.set(endpoint, n);
      if (endpoint.includes("2026-07-22..2026-07-28") && endpoint.endsWith("page=1") && n === 1) {
        return ghFailure("HTTP 502\n");
      }
      if (endpoint.includes("2026-07-15..2026-07-21") && endpoint.endsWith("page=1") && n === 1) {
        return ghFailure("read tcp 10.0.0.1:443: connection reset by peer\n");
      }
      return ghPayload(page);
    });
    assert.ok(!env.gaps.some((g) => g.code === "forge-query-failed"));
    assert.equal(env.status, "ok");
  } finally {
    fx.cleanup();
  }
});

test("ci-health does not retry a rate-limited page", async () => {
  const fx = githubFixture("ci-health-ratelimit-");
  try {
    let apiCalls = 0;
    const env = await runAtNow(fx, () => {
      apiCalls += 1;
      return ghFailure("gh: You have exceeded a secondary rate limit (HTTP 403)\n");
    });
    assert.equal(apiCalls, 12, "each page is sent once");
    assert.ok(env.gaps.some((g) => g.code === "forge-query-failed"));
  } finally {
    fx.cleanup();
  }
});

test("ci-health names the window and page of a page that fails twice", async () => {
  const fx = githubFixture("ci-health-fail-");
  try {
    const env = await runAtNow(fx, () => ghFailure("HTTP 502\n"));
    const gap = env.gaps.find((g) => g.code === "forge-query-failed");
    assert.equal(gap?.detail, "gh api failed for window 2026-07-01..2026-07-07 page 1: HTTP 502");
  } finally {
    fx.cleanup();
  }
});

test("runReadOnlyCmdAsync gives the child an ended stdin so a stdin reader exits", async () => {
  const res = await runReadOnlyCmdAsync(process.execPath, [
    "-e",
    "let n = 0; process.stdin.on('data', (d) => { n += d.length; }); process.stdin.on('end', () => process.stdout.write(String(n)));",
  ]);
  assert.deepEqual([res.status, res.stdout], [0, "0"]);
});

test("runReadOnlyCmdAsync returns the runReadOnlyCmd result shape for exit codes and missing binaries", async () => {
  const ok = await runReadOnlyCmdAsync(process.execPath, ["-e", "process.stdout.write(process.env.GIT_TERMINAL_PROMPT)"]);
  assert.deepEqual([ok.status, ok.stdout, ok.error], [0, "0", undefined]);

  const failed = await runReadOnlyCmdAsync(process.execPath, ["-e", "process.stderr.write('boom'); process.exit(3)"]);
  assert.deepEqual([failed.status, failed.stderr, failed.error], [3, "boom", undefined]);

  const missing = await runReadOnlyCmdAsync("stage1-no-such-binary-xyz", []);
  assert.equal(missing.status, null);
  assert.equal(missing.error?.code, "ENOENT");
});

test("ci-health bounded and date options keep their error text and exit code 2", () => {
  const cases = [
    ["--window-days", "366", 'error: --window-days "366" must be an integer between 1 and 365\n'],
    ["--bucket-days", "0", 'error: --bucket-days "0" must be an integer between 1 and 90\n'],
    ["--max-files", "50001", 'error: --max-files "50001" must be an integer between 1 and 50000\n'],
    ["--now", "soon", 'error: --now "soon" is not a valid ISO date\n'],
  ];
  for (const [flag, value, message] of cases) {
    const res = runCli([flag, value]);
    assert.deepEqual([res.status, res.stdout, res.stderr], [2, "", message]);
  }
  const opts = parseArgs(["--window-days", "365", "--bucket-days", "90", "--max-files", "50000", "--now", "1970-01-02"]);
  assert.deepEqual([opts.windowDays, opts.bucketDays, opts.maxFiles, opts.now], [365, 90, 50000, 86400000]);
});

test("the static scans report each floating reference with its line, original text, and reason", () => {
  const workflow = [
    "      - uses: docker://alpine:edge",
    "      - uses: Acme/Tool@HEAD",
    "      - uses: ./local",
    "        image: registry.example.com:5000/app",
    `        image: node@sha256:${"a".repeat(64)}`,
    "        image: $IMAGE",
  ].join("\n");
  assert.deepEqual(analyzeWorkflowStatic("w.yml", workflow, { repoHasDocs: false, repoHasLockfiles: false }).unpinned, [
    { line: 1, ref: "docker://alpine:edge", reason: "floating :edge tag" },
    { line: 2, ref: "Acme/Tool@HEAD", reason: "floating @HEAD branch/tag" },
    { line: 4, ref: "registry.example.com:5000/app", reason: "untagged (implicit :latest)" },
  ]);
  const dockerfile = "FROM --platform=linux/amd64 golang:1.25 AS Build\nFROM build\nFROM scratch\nFROM Nginx:LATEST AS nginx\nFROM node AS node\n";
  assert.deepEqual(analyzeContainerStatic("Dockerfile", dockerfile), [
    { line: 4, ref: "Nginx:LATEST", reason: "floating :latest tag" },
    { line: 5, ref: "node", reason: "untagged (implicit :latest)" },
  ]);
  assert.deepEqual(analyzeContainerStatic("compose.yml", "services:\n  db:\n    image: 'postgres'\n"), [
    { line: 3, ref: "postgres", reason: "untagged (implicit :latest)" },
  ]);
});

test("a restore-keys block that repeats the exact cache key is reported", () => {
  for (const restore of ["restore-keys: |\n            k-${{ runner.os }}", "restore-keys: k-${{ runner.os }}"]) {
    const workflow = `jobs:\n  t:\n    steps:\n      - uses: actions/cache@v4\n        with:\n          key: k-\${{ runner.os }}\n          ${restore}\n`;
    const { cacheIssues } = analyzeWorkflowStatic("w.yml", workflow, { repoHasDocs: false, repoHasLockfiles: false });
    assert.deepEqual(cacheIssues.map((c) => c.kind), ["redundant-restore-key"], restore);
  }
});
