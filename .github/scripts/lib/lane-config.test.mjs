// test-scope: .github/automation-lanes.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { REPO_ROOT as REPO } from "./github-repo-root.mjs";
import { tempDir } from "./github-test-helpers.mjs";
import {
  CONFIG_PATH,
  readIssueStatus,
  readLaneBlock,
  readLaneConfig,
  readModelRoute,
  readPostMerge,
  readRedMain,
} from "./lane-config.mjs";

const SCRIPT = fileURLToPath(new URL("./lane-config.mjs", import.meta.url));

test("the shipped .github/automation-lanes.json holds valid issueStatus, postMerge, redMain, modelRoutes and lanes", () => {
  const config = readLaneConfig(REPO);
  assert.match(config.agentIdentity, /^[A-Za-z0-9]+(-[A-Za-z0-9]+)*\[bot\]$/);
  const status = readIssueStatus(REPO);
  assert.equal(status["field-id"], 48484079);
  assert.equal(status.options["86380005"], "needs-human");
  const postMerge = readPostMerge(REPO);
  assert.equal(postMerge.agentIdentity, config.agentIdentity);
  assert.deepEqual(postMerge.paths["owner-agent"], { mode: "record", enqueuers: ["kyle-sexton"] });
  const redMain = readRedMain(REPO);
  assert.equal(redMain.agentIdentity, config.agentIdentity);
  assert.equal(redMain.redMain["dry-run"], true);
  assert.equal(redMain.redMain["confirm-wait-minutes"], 55);
  assert.throws(() => readModelRoute(REPO, "verify-pr"), /has no modelRoutes\.verify-pr block/);
  assert.deepEqual(readModelRoute(REPO, "apply-changelog"), {
    profile: "apply-changelog",
    model: "opus",
    effort: "high",
    "max-turns": "90",
  });
  assert.deepEqual(readModelRoute(REPO, "verify-env-scrub"), {
    profile: "summary",
    model: "sonnet",
    effort: "medium",
    "max-turns": "6",
  });
  assert.deepEqual(
    Object.keys(config.modelRoutes).sort((a, b) => a.localeCompare(b)),
    ["apply-changelog", "verify-env-scrub"],
  );
  for (const lane of [
    "on-claude-code-release",
    "pr-run-plugin-evals",
    "upstream-apply-changelog",
  ]) {
    assert.equal(readLaneBlock(REPO, lane).enabled, true, lane);
  }
  assert.equal(readLaneBlock(REPO, "upstream-apply-changelog")["daily-cap"], 3);
});

test("readLaneConfig refuses symlinks resolving outside base-path", () => {
  const outside = tempDir("lane-config-outside-");
  const base = tempDir("lane-config-base-");
  try {
    writeFileSync(path.join(outside, "escape.json"), '{"agentIdentity":"evil[bot]"}');
    mkdirSync(path.join(base, ".github"), { recursive: true });
    symlinkSync(path.join(outside, "escape.json"), path.join(base, CONFIG_PATH));
    assert.throws(() => readLaneConfig(base), /resolves outside base-path/);
  } finally {
    rmSync(outside, { recursive: true, force: true });
    rmSync(base, { recursive: true, force: true });
  }
});

test("the CLI runs when it is started through a symlinked path", () => {
  const dir = tempDir("lane-config-link-");
  try {
    symlinkSync(REPO, path.join(dir, "base"));
    const run = spawnSync(
      process.execPath,
      [path.join(dir, "base", path.relative(REPO, SCRIPT)), "model-route"],
      { env: { PATH: process.env.PATH }, encoding: "utf8" },
    );
    assert.equal(run.status, 1);
    assert.match(run.stdout, /usage: lane-config\.mjs model-route <route>/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("readModelRoute validates model, effort and max-turns, and CLI writes GITHUB_OUTPUT", () => {
  const dir = tempDir("lane-config-cli-");
  try {
    const out = path.join(dir, "github-output");
    writeFileSync(out, "");
    const res = spawnSync(process.execPath, [SCRIPT, "model-route", "apply-changelog"], {
      env: { PATH: process.env.PATH, BASE_PATH: REPO, GITHUB_OUTPUT: out },
      encoding: "utf8",
    });
    assert.equal(res.status, 0, res.stderr);
    const written = Object.fromEntries(
      readFileSync(out, "utf8")
        .trim()
        .split("\n")
        .map((line) => line.split("=")),
    );
    assert.deepEqual(written, {
      profile: "apply-changelog",
      model: "opus",
      effort: "high",
      "max-turns": "90",
    });
    mkdirSync(path.join(dir, ".github"), { recursive: true });
    for (const [invalid, message] of [
      [{ model: "Bad Model" }, /not a valid model name/],
      [{ model: "haiku" }, /rejects retired haiku model/],
      [{ model: "claude-haiku-5-5" }, /rejects retired haiku model/],
      [{ effort: "bogus" }, /not a valid effort level/],
      [{ "max-turns": 0 }, /positive integer/],
    ]) {
      const bad = { model: "opus", effort: "high", "max-turns": 10, ...invalid };
      writeFileSync(path.join(dir, CONFIG_PATH), JSON.stringify({ modelRoutes: { bad } }));
      assert.throws(() => readModelRoute(dir, "bad"), message);
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
