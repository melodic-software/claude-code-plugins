// test-scope: .github/capabilities/measure-skill-edit/run-hill-climb.ts .github/scripts/measure-skill-edit/report-harness-problems.mjs .github/scripts/lib/step-runtime.mjs .github/scripts/lib/gate-expression.mjs .github/scripts/lib/github-repo-root.mjs .github/scripts/lib/workflow-text.mjs .github/workflows/measure-skill-edit.yml .github/workflows/_measure-skill-edit-propose.yml .github/workflows/_measure-skill-edit-compare.yml lib/publish-gate.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { pathToFileURL } from "node:url";

import { evaluate as evalIf } from "../../scripts/lib/gate-expression.mjs";
import { repoPath } from "../../scripts/lib/github-repo-root.mjs";
import { workflowText } from "../../scripts/lib/workflow-text.mjs";
import { renderHarnessProblems } from "../../scripts/measure-skill-edit/report-harness-problems.mjs";
import { checkInputs, checkSpend, collectProposal, stageWin, unpackPublishInputs } from "./run-hill-climb.ts";

const { scanLeak } = await import(pathToFileURL(repoPath("lib/publish-gate.mjs")).href);
const PROPOSE_WORKFLOW = fs.readFileSync(repoPath(".github/workflows/_measure-skill-edit-propose.yml"), "utf8");
const proposeWf = workflowText(PROPOSE_WORKFLOW);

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
  assert.deepEqual(
    fs
      .readFileSync(path.join(out, "manifest.sha256"), "utf8")
      .split("\n")
      .map((line) => line.slice(66)),
    [
      "./a/results.json",
      "./a/summary.md",
      "./a/validity.txt",
      "./b/results.json",
      "./b/summary.md",
      "./b/validity.txt",
      "./edit.patch",
      "./win-test.txt",
      "",
    ],
  );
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

test("collectProposal records harnessProblems count without writing problem text to step summary", () => {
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
    fs.writeFileSync(summary, "", "utf8");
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
    const summaryText = fs.readFileSync(summary, "utf8");
    assert.match(summaryText, /^gate: proposal: the model proposed no edit;/m);
    assert.equal(summaryText.includes("missing_file"), false);
    assert.equal(summaryText.includes("evals/case-1.yaml"), false);
    assert.equal(summaryText.includes("Harness problems reported"), false);
  } finally {
    process.chdir(prevCwd);
  }
});

test("token-shaped harnessProblems never reach GITHUB_STEP_SUMMARY before or after scan-upload", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "hill-leak-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const prevCwd = process.cwd();
  const token = `${"sk-ant-"}api03-${"X".repeat(36)}`;
  const propPath = path.join(temp, "proposal", "proposal.json");
  const summary = path.join(temp, "summary.md");

  try {
    fs.mkdirSync(path.join(temp, ".base/.github/scripts/read-patch"), { recursive: true });
    fs.writeFileSync(
      path.join(temp, ".base/.github/scripts/read-patch/check-permission-mode.sh"),
      "#!/usr/bin/env bash\nexit 0\n",
      { mode: 0o755 },
    );
    const outFile = path.join(temp, "structured.json");
    const ghOut = path.join(temp, "gh-out.txt");
    fs.writeFileSync(summary, "", "utf8");
    fs.writeFileSync(
      outFile,
      JSON.stringify({
        file: "plugins/testing/skills/write/SKILL.md",
        old_string: "a",
        new_string: "b",
        rationale: "fix",
        findings: [],
        harnessProblems: [`env: bash: leaked ${token}`],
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
    assert.equal(
      fs.readFileSync(summary, "utf8"),
      "",
      "collectProposal must never write harnessProblems to GITHUB_STEP_SUMMARY before scan-upload",
    );
  } finally {
    process.chdir(prevCwd);
  }

  assert.equal(fs.existsSync(propPath), true);
  assert.equal(scanLeak(fs.readFileSync(propPath)).block, "Anthropic key");

  const jobSteps = proposeWf.steps("generate-edit");
  const scanIndex = jobSteps.findIndex((s) => s.name === "Scan the upload for credentials");
  const reportIndex = jobSteps.findIndex((s) => s.name === "Report harness problems");
  assert.ok(scanIndex >= 0 && reportIndex > scanIndex, "Report harness problems must run after scan-upload");
  const reportExpr = proposeWf.stepNamed("generate-edit", "Report harness problems").if;
  assert.notEqual(reportExpr, "", "Report harness problems must be gated");
  assert.equal(
    evalIf(reportExpr, { "steps.collect.outcome": "success", "steps.scan-upload.outputs.clean": "false" }),
    false,
  );
  assert.equal(
    evalIf(reportExpr, { "steps.collect.outcome": "success", "steps.scan-upload.outputs.clean": "" }),
    false,
  );
  assert.equal(
    evalIf(reportExpr, { "steps.collect.outcome": "success", "steps.scan-upload.outputs.clean": "true" }),
    true,
  );

  const reportScript = repoPath(".github/scripts/measure-skill-edit/report-harness-problems.mjs");
  const blockedRun = spawnSync(process.execPath, [reportScript], {
    env: { PATH: process.env.PATH, PROBLEMS_FILE: propPath, GITHUB_STEP_SUMMARY: summary },
    encoding: "utf8",
  });
  assert.equal(blockedRun.status, 1);
  const blockedSummary = fs.readFileSync(summary, "utf8");
  assert.match(blockedSummary, /rule `Anthropic key`/u);
  assert.equal(blockedSummary.includes(token), false, "token must never appear in GITHUB_STEP_SUMMARY");

  const cleanPayload = JSON.stringify({
    harnessProblems: ["missing_file: evals/case-1.yaml\nwith <tag> & `code`", "   "],
  });
  const cleanRes = renderHarnessProblems(Buffer.from(cleanPayload, "utf8"));
  assert.equal(cleanRes.blocked, false);
  assert.match(
    cleanRes.summary,
    /### Harness problems reported by `measure-skill-edit`\n\n- missing\\_file: evals\/case-1\.yaml with &lt;tag&gt; &amp; \\`code\\`\n\n/u,
  );
});
