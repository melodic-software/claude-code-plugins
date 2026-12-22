// test-scope: .github/workflows/_upstream-apply-changelog-leg.yml lib/publish-gate.mjs
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { evaluate as evalIf } from "../lib/gate-expression.mjs";
import { repoPath } from "../lib/github-repo-root.mjs";
import { ifOf as ifOfIndented, workflowText } from "../lib/workflow-text.mjs";
import { renderHarnessProblems } from "./report-harness-problems.mjs";

const { scanLeak } = await import(pathToFileURL(repoPath("lib/publish-gate.mjs")).href);

const LEG_WORKFLOW = readFileSync(repoPath(".github/workflows/_upstream-apply-changelog-leg.yml"), "utf8");
const legWf = workflowText(LEG_WORKFLOW);
const ifOf = (step) => ifOfIndented(step, 8);

test("stage-output never writes GITHUB_STEP_SUMMARY directly and gates token-shaped harness problems behind scan-upload even with no plan", (t) => {
  const work = mkdtempSync(join(tmpdir(), "uac-harness-problems-"));
  t.after(() => rmSync(work, { recursive: true, force: true }));
  const repo = join(work, "repo");
  const trusted = join(work, "trusted");
  mkdirSync(repo, { recursive: true });
  const env = {
    PATH: process.env.PATH,
    HOME: work,
    GIT_CONFIG_GLOBAL: "/dev/null",
    GIT_CONFIG_NOSYSTEM: "1",
    GIT_AUTHOR_NAME: "t",
    GIT_AUTHOR_EMAIL: "t@t",
    GIT_COMMITTER_NAME: "t",
    GIT_COMMITTER_EMAIL: "t@t",
  };
  const git = (...args) => execFileSync("git", ["-C", repo, ...args], { env, encoding: "utf8" }).trim();
  git("init", "-q", "-b", "main");
  writeFileSync(join(repo, "base.txt"), "base\n");
  git("add", "base.txt");
  git("commit", "-qm", "base");
  const base = git("rev-parse", "HEAD");
  execFileSync("git", ["clone", "-q", "--depth", "1", `file://${repo}`, trusted], { env });

  const token = `${"sk-ant-"}api03-${"X".repeat(36)}`;
  mkdirSync(join(repo, ".work"), { recursive: true });
  writeFileSync(
    join(repo, ".work", "harness-problems.jsonl"),
    `${JSON.stringify({ kind: "env", path_or_tool: "bash", detail: `leaked ${token}` })}\n`,
  );

  const stageScript = fileURLToPath(new URL("./stage-output.sh", import.meta.url));
  const reportScript = fileURLToPath(new URL("./report-harness-problems.mjs", import.meta.url));
  const out = join(work, "staged-out");
  const ghOut = join(work, "gh-out");
  const summary = join(work, "summary.md");
  writeFileSync(ghOut, "");
  writeFileSync(summary, "");

  execFileSync("bash", [stageScript], {
    cwd: repo,
    env: {
      ...env,
      OUT: out,
      RELEASE: "2.1.300",
      BASE_SHA: base,
      TRUSTED: trusted,
      GITHUB_OUTPUT: ghOut,
      GITHUB_STEP_SUMMARY: summary,
      ARTIFACT_NAME: "staged-demo",
    },
  });

  const outputs = readFileSync(ghOut, "utf8");
  assert.match(outputs, /^has-output=false$/m);
  assert.match(outputs, /^has-harness-problems=true$/m);
  assert.match(outputs, /^harness-problems=1$/m);
  assert.equal(readFileSync(summary, "utf8"), "", "stage-output must never write GITHUB_STEP_SUMMARY before scanning");

  const stagedFile = join(out, "scan-only", "harness-problems.json");
  assert.equal(existsSync(stagedFile), true);
  assert.equal(scanLeak(readFileSync(stagedFile)).block, "Anthropic key");

  const scanStep = legWf.stepNamed("apply-changelog", "Scan unpacked bundle objects for credentials").text;
  const reportStep = legWf.stepNamed("apply-changelog", "Report harness problems").text;
  const scanExpr = ifOf(scanStep);
  const reportExpr = ifOf(reportStep);
  assert.equal(
    evalIf(scanExpr, { "steps.stage.outputs.has-output": "false", "steps.stage.outputs.has-harness-problems": "true" }),
    true,
  );
  assert.equal(
    evalIf(scanExpr, { "steps.stage.outputs.has-output": "false", "steps.stage.outputs.has-harness-problems": "false" }),
    false,
  );
  assert.equal(
    evalIf(reportExpr, { "steps.stage.outputs.has-harness-problems": "true", "steps.stage-objects-scan.outputs.clean": "false" }),
    false,
  );
  assert.equal(
    evalIf(reportExpr, { "steps.stage.outputs.has-harness-problems": "true", "steps.stage-objects-scan.outputs.clean": "true" }),
    true,
  );

  const blockedRun = spawnSync(process.execPath, [reportScript], {
    env: { ...env, PROBLEMS_FILE: stagedFile, GITHUB_STEP_SUMMARY: summary },
    encoding: "utf8",
  });
  assert.equal(blockedRun.status, 1);
  const blockedSummary = readFileSync(summary, "utf8");
  assert.match(blockedSummary, /rule `Anthropic key`/);
  assert.equal(blockedSummary.includes(token), false, "blocked token must never appear in GITHUB_STEP_SUMMARY");

  const cleanFile = join(work, "clean-harness-problems.json");
  writeFileSync(cleanFile, `${JSON.stringify({ harnessProblems: ["env: bash: missing <tool> & `flag`"] })}\n`);
  const cleanRes = renderHarnessProblems(readFileSync(cleanFile));
  assert.equal(cleanRes.blocked, false);
  assert.match(cleanRes.summary, /^- env: bash: missing &lt;tool&gt; &amp; \\`flag\\`$/m);
});
