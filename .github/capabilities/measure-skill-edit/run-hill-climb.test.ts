// test-scope: .github/capabilities/measure-skill-edit/run-hill-climb.ts .github/scripts/lib/step-runtime.mjs .github/workflows/measure-skill-edit.yml .github/workflows/_measure-skill-edit-propose.yml .github/workflows/_measure-skill-edit-compare.yml
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { checkInputs, checkSpend, collectProposal, stageWin, unpackPublishInputs } from "./run-hill-climb.ts";

test("checkSpend fails closed when kill switch is off or upstream is degraded", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "hill-spend-"));
  const summary = path.join(temp, "summary.md");
  assert.equal(checkSpend({ KILL: "true", DEGRADED: "false", GITHUB_STEP_SUMMARY: summary }), 0);
  assert.equal(checkSpend({ KILL: "false", KILL_REASON: "disabled", GITHUB_STEP_SUMMARY: summary }), 1);
  assert.match(fs.readFileSync(summary, "utf8"), /gate: kill-switch:/u);
  assert.equal(checkSpend({ KILL: "true", DEGRADED: "true", DEGRADED_REASON: "outage", GITHUB_STEP_SUMMARY: summary }), 1);
  assert.match(fs.readFileSync(summary, "utf8"), /gate: upstream-degraded:/u);
});

test("checkInputs rejects malformed names and flag-shaped tags", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "hill-inputs-"));
  const summary = path.join(temp, "summary.md");
  assert.equal(checkInputs({ PLUGIN: "Bad_Name", SKILL: "x", GITHUB_STEP_SUMMARY: summary }), 1);
  assert.equal(checkInputs({ PLUGIN: "testing", SKILL: "write", TAG: "--bad", GITHUB_STEP_SUMMARY: summary }), 1);
});

test("stageWin copies pass files and emits verifiable manifest-sha256", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "hill-stage-"));
  const win = path.join(temp, "win");
  const out = path.join(temp, "out");
  const ghOut = path.join(temp, "gh-out.txt");
  fs.mkdirSync(path.join(win, "a"), { recursive: true });
  fs.mkdirSync(path.join(win, "b"), { recursive: true });
  for (const rel of [
    "edit.patch",
    "win-test.txt",
    "a/results.json",
    "a/summary.md",
    "a/validity.txt",
    "b/results.json",
    "b/summary.md",
    "b/validity.txt",
  ]) {
    fs.writeFileSync(path.join(win, rel), `sample ${rel}\n`, "utf8");
  }
  assert.equal(stageWin({ WIN: win, OUT: out, GITHUB_OUTPUT: ghOut }), 0);
  const output = fs.readFileSync(ghOut, "utf8");
  assert.match(output, /^manifest-sha256=[0-9a-f]{64}$/mu);
  assert.equal(fs.existsSync(path.join(out, "manifest.sha256")), true);
});

test("unpackPublishInputs extracts flat outputs from needs JSON", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "hill-unpack-"));
  const ghOut = path.join(temp, "gh-out.txt");
  const needs = {
    "measure-baseline": { outputs: { "artifact-id": "11", "manifest-sha256": "aa" } },
    "measure-baseline-again": { outputs: { "artifact-id": "12", "manifest-sha256": "bb" } },
    "measure-edit": { outputs: { "artifact-id": "13", "manifest-sha256": "cc" } },
    "generate-edit": { result: "success", outputs: { proceed: "true", "artifact-id": "14" } },
    scan: { result: "success", outputs: { "artifact-id": "15", sha256: "dd" } },
  };
  assert.equal(unpackPublishInputs({ NEEDS_JSON: JSON.stringify(needs), GITHUB_OUTPUT: ghOut }), 0);
  const text = fs.readFileSync(ghOut, "utf8");
  assert.match(text, /^a-id=11$/m);
  assert.match(text, /^b-sum=cc$/m);
  assert.match(text, /^propose-result=success$/m);
  assert.match(text, /^edit-sha256=dd$/m);
});

test("collectProposal persists sanitized harnessProblems in step summary and outputs", () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "hill-collect-"));
  const prevCwd = process.cwd();
  try {
    fs.mkdirSync(path.join(temp, ".base/.github/scripts/read-patch"), { recursive: true });
    fs.writeFileSync(
      path.join(temp, ".base/.github/scripts/read-patch/check-permission-mode.sh"),
      "#!/usr/bin/env bash\nexit 0\n",
      { mode: 0o755 },
    );
    const outFile = path.join(temp, "structured.json");
    const ghOut = path.join(temp, "gh-out.txt");
    const summary = path.join(temp, "summary.md");
    fs.writeFileSync(
      outFile,
      JSON.stringify({
        file: "none",
        old_string: "none",
        new_string: "",
        rationale: "broken grader fixture",
        findings: [],
        harnessProblems: ["missing_file: evals/case-1.yaml not found", "   "],
      }),
      "utf8",
    );
    process.chdir(temp);
    const rc = collectProposal({
      ...process.env,
      RUNNER_TEMP: temp,
      OUTPUT_FILE: outFile,
      GITHUB_OUTPUT: ghOut,
      GITHUB_STEP_SUMMARY: summary,
      GITHUB_RUN_ID: "42",
    });
    assert.equal(rc, 0);
    assert.match(fs.readFileSync(ghOut, "utf8"), /^harness-problems=1$/m);
    assert.match(
      fs.readFileSync(summary, "utf8"),
      /### Harness problems reported by `measure-skill-edit`[\s\S]*missing\\_file: evals\/case-1\.yaml not found/u,
    );
  } finally {
    process.chdir(prevCwd);
  }
});
