import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { buildDateWindows, parseArgs, runCiHealth } from "./ci-health.mjs";
import { assertValidCandidateHandoff, createFixtureDir, makeCleanEnv, snapshotTree } from "./stage1-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const SCRIPT = fileURLToPath(new URL("./ci-health.mjs", import.meta.url));

function runCli(args, extraEnv = {}) {
  return spawnSync(process.execPath, [SCRIPT, ...args], {
    encoding: "utf8",
    env: makeCleanEnv(extraEnv),
  });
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
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "gap");
    assert.equal(env.candidates.length, 0);
    assert.ok(env.gaps.some((g) => g.code === "not-a-repository"));
    assert.equal(snapshotTree(fx.dir), before, "must be strictly read-only");
  } finally {
    fx.cleanup();
  }
});

test("ci-health records non-github-forge gap on non-GitHub remotes", () => {
  const fx = createFixtureDir("ci-health-gitlab-");
  try {
    fx.git(["init", "-q", "-b", "main"]);
    fx.git(["remote", "add", "origin", "https://gitlab.example.com/team/service.git"]);
    const res = runCli(["--repo", fx.dir, "--json", "--unattended"]);
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "gap");
    assert.equal(env.repo, "gitlab.example.com/team/service");
    assert.ok(env.gaps.some((g) => g.code === "non-github-forge"));
  } finally {
    fx.cleanup();
  }
});

test("ci-health detects unpinned workflow actions, container images, doc-only triggers, and cache issues with missing gh gap", () => {
  const fx = createFixtureDir("ci-health-static-");
  try {
    fx.git(["init", "-q", "-b", "main"]);
    fx.git(["remote", "add", "origin", "https://github.com/acme/widget.git"]);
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
    const env = runCiHealth(parseArgs(["--repo", fx.dir, "--json", "--unattended"]), {
      runCmd: (bin) => {
        if (bin === "gh") return { status: null, error: new Error("ENOENT"), stdout: "", stderr: "" };
        throw new Error(`unexpected bin ${bin}`);
      },
    });
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "partial");
    assert.equal(env.repo, "github.com/acme/widget");
    assert.ok(env.gaps.some((g) => g.code === "tool-missing" && g.surface === "gh"));

    const authEnv = runCiHealth(parseArgs(["--repo", fx.dir, "--json", "--unattended"]), {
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

test("ci-health queries bounded created date windows, computes failure ratio, unchanged-SHA retry rate, and duration trends without /timing", () => {
  const fx = createFixtureDir("ci-health-forge-");
  try {
    fx.git(["init", "-q", "-b", "main"]);
    fx.git(["remote", "add", "origin", "git@github.com:acme/service.git"]);
    fx.write(
      ".github/workflows/ci.yml",
      [
        "name: CI",
        "on:",
        "  push:",
        "    paths-ignore: ['**.md', 'docs/**']",
        "jobs:",
        "  test:",
        "    runs-on: ubuntu-latest",
        "    steps:",
        "      - uses: actions/checkout@11bd71901bbe5b1630ceea73d27597364c9af683",
      ].join("\n"),
    );

    const mockBin = join(fx.dir, ".mock-bin");
    mkdirSync(mockBin, { recursive: true });
    const logFile = join(fx.dir, ".gh-calls.log");
    const mockGh = join(mockBin, "gh");
    writeFileSync(
      mockGh,
      `#!/usr/bin/env node
const fs = require("node:fs");
const args = process.argv.slice(2);
fs.appendFileSync(${JSON.stringify(logFile)}, args.join(" ") + "\\n");
if (args[0] === "--version") { console.log("gh version 2.60.0"); process.exit(0); }
if (args[0] === "auth" && args[1] === "status") { console.log("Logged in"); process.exit(0); }
if (args[0] === "api") {
  const url = args[1] || "";
  if (url.includes("2026-07-01..2026-07-07")) {
    console.log(JSON.stringify({
      total_count: 2,
      workflow_runs: [
        { name: "CI", workflow_id: 1, status: "completed", conclusion: "success", run_attempt: 1, head_sha: "aaa", run_started_at: "2026-07-02T00:00:00Z", updated_at: "2026-07-02T00:02:00Z" },
        { name: "CI", workflow_id: 1, status: "completed", conclusion: "failure", run_attempt: 2, head_sha: "bbb", run_started_at: "2026-07-03T00:00:00Z", updated_at: "2026-07-03T00:02:00Z" }
      ]
    }));
    process.exit(0);
  }
  if (url.includes("2026-07-22..2026-07-28")) {
    console.log(JSON.stringify({
      total_count: 3,
      workflow_runs: [
        { name: "CI", workflow_id: 1, status: "completed", conclusion: "failure", run_attempt: 1, head_sha: "ccc", run_started_at: "2026-07-23T00:00:00Z", updated_at: "2026-07-23T00:05:00Z" },
        { name: "CI", workflow_id: 1, status: "completed", conclusion: "success", run_attempt: 2, head_sha: "ccc", run_started_at: "2026-07-23T00:10:00Z", updated_at: "2026-07-23T00:15:00Z" },
        { name: "CI", workflow_id: 1, status: "completed", conclusion: "success", run_attempt: 1, head_sha: "ddd", run_started_at: "2026-07-25T00:00:00Z", updated_at: "2026-07-25T00:05:00Z" }
      ]
    }));
    process.exit(0);
  }
  console.log(JSON.stringify({ total_count: 0, workflow_runs: [] }));
  process.exit(0);
}
process.exit(1);
`,
    );
    chmodSync(mockGh, 0o755);

    const res = runCli(
      ["--repo", fx.dir, "--json", "--unattended", "--now", "2026-07-28T12:00:00Z"],
      { PATH: `${mockBin}:${process.env.PATH}` },
    );
    assert.equal(res.status, 0, res.stderr);
    const env = JSON.parse(res.stdout);
    assertValidCandidateHandoff(env);
    assert.equal(env.status, "ok");

    const calls = readFileSync(logFile, "utf8").trim().split("\n");
    assert.ok(!calls.some((c) => c.includes("/timing")), "must NEVER call /timing endpoint");
    const apiCalls = calls.filter((c) => c.startsWith("api "));
    assert.equal(apiCalls.length, 4, "must query 4 bounded weekly created windows");
    assert.ok(apiCalls.every((c) => /created=\d{4}-\d{2}-\d{2}\.\.\d{4}-\d{2}-\d{2}/.test(c)));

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

test("ci-health rejects unknown flags and missing --repo with non-zero exit and no stdout envelope", () => {
  const badFlag = runCli(["--not-a-flag"]);
  assert.notEqual(badFlag.status, 0);
  assert.equal(badFlag.stdout, "");

  const badRepo = runCli(["--repo", "/nonexistent-path-ci-health-xyz", "--json"]);
  assert.notEqual(badRepo.status, 0);
  assert.equal(badRepo.stdout, "");
});
