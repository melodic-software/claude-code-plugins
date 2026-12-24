// test-scope: .github/capabilities/pr-checks/read-queue-rules.ts .github/actions/log-api-budget/api-budget.bash .github/scripts/lib/step-runtime.mjs .github/scripts/pr-merge/merge-holds.mjs .github/scripts/pr-merge/hold-path-classes.json
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { readQueueRules } from "./read-queue-rules.ts";

const MERGE_HOLDS = fileURLToPath(
  new URL("../../scripts/pr-merge/merge-holds.mjs", import.meta.url),
);
const HOLD_PATH_CLASSES = fileURLToPath(
  new URL("../../scripts/pr-merge/hold-path-classes.json", import.meta.url),
);
const API_BUDGET = fileURLToPath(
  new URL("../../actions/log-api-budget/api-budget.bash", import.meta.url),
);

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "read-queue-rules-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("readQueueRules warns and returns ok=false on invalid SHA", () => {
  withTempDir((dir) => {
    const logs: string[] = [];
    const outFile = join(dir, "out");
    writeFileSync(outFile, "");
    const res = readQueueRules({
      baseSha: "not-a-sha",
      runnerTemp: dir,
      githubOutput: outFile,
      log: (line) => logs.push(line),
    });
    assert.equal(res.ok, false);
    assert.equal(readFileSync(outFile, "utf8"), "");
    assert.equal(logs.length, 1);
    assert.match(logs[0] ?? "", /^::warning::the base commit 'not-a-sha' could not be read/);
  });
});

test("readQueueRules extracts merge-holds, api-budget, tracker.json, and pin-hold from origin SHA", () => {
  withTempDir((dir) => {
    const gitEnv = {
      PATH: process.env.PATH,
      HOME: dir,
      GIT_CONFIG_GLOBAL: "/dev/null",
      GIT_CONFIG_NOSYSTEM: "1",
      GIT_AUTHOR_NAME: "t",
      GIT_AUTHOR_EMAIL: "t@t",
      GIT_COMMITTER_NAME: "t",
      GIT_COMMITTER_EMAIL: "t@t",
    };
    const seed = join(dir, "seed");
    const origin = join(dir, "origin.git");
    const clone = join(dir, "clone");
    mkdirSync(join(seed, ".github/scripts/pr-merge"), { recursive: true });
    mkdirSync(join(seed, ".github/actions/log-api-budget"), { recursive: true });
    mkdirSync(join(seed, "docs/conventions"), { recursive: true });
    copyFileSync(MERGE_HOLDS, join(seed, ".github/scripts/pr-merge/merge-holds.mjs"));
    copyFileSync(HOLD_PATH_CLASSES, join(seed, ".github/scripts/pr-merge/hold-path-classes.json"));
    copyFileSync(API_BUDGET, join(seed, ".github/actions/log-api-budget/api-budget.bash"));
    writeFileSync(
      join(seed, "docs/conventions/work-items.yaml"),
      "tracker:\n  config:\n    role_labels:\n      human-gated: hitl\n",
    );
    writeFileSync(join(seed, "docs/conventions/pr-pipeline.yaml"), "merge:\n  pin-hold: true\n");
    execFileSync("git", ["init", "-q", "-b", "main", seed], { env: gitEnv });
    execFileSync("git", ["-C", seed, "add", "-A"], { env: gitEnv });
    execFileSync("git", ["-C", seed, "-c", "commit.gpgsign=false", "commit", "-q", "-m", "base"], {
      env: gitEnv,
    });
    const baseSha = execFileSync("git", ["-C", seed, "rev-parse", "HEAD"], {
      env: gitEnv,
      encoding: "utf8",
    }).trim();
    execFileSync("git", ["clone", "-q", "--bare", seed, origin], { env: gitEnv });
    execFileSync("git", ["-C", origin, "config", "uploadpack.allowAnySHA1InWant", "true"], {
      env: gitEnv,
    });
    execFileSync("git", ["clone", "-q", origin, clone], { env: gitEnv });

    const outFile = join(dir, "github-output");
    writeFileSync(outFile, "");
    const res = readQueueRules({
      baseSha,
      runnerTemp: join(dir, "runner"),
      githubOutput: outFile,
      cwd: clone,
    });
    assert.equal(res.ok, true);
    assert.equal(readFileSync(outFile, "utf8"), "ok=true\n");
    assert.equal(
      readFileSync(join(res.dir, "hold-path-classes.json"), "utf8"),
      readFileSync(HOLD_PATH_CLASSES, "utf8"),
    );
    assert.equal(readFileSync(join(res.dir, "pin-hold"), "utf8").trim(), "true");
    assert.deepEqual(JSON.parse(readFileSync(join(res.dir, "tracker.json"), "utf8")), {
      config: { role_labels: { "human-gated": "hitl" } },
    });
  });
});

test("readQueueRules gives the same warning when the base commit cannot be fetched", () => {
  withTempDir((dir) => {
    const logs: string[] = [];
    const baseSha = "0".repeat(40);
    const res = readQueueRules({
      baseSha,
      runnerTemp: dir,
      cwd: dir,
      log: (line) => logs.push(line),
    });
    assert.deepEqual(res, { ok: false, dir: join(dir, "queue-rules") });
    assert.deepEqual(logs, [
      `::warning::the base commit '${baseSha}' could not be read; ci-status judges the holds.`,
    ]);
  });
});
