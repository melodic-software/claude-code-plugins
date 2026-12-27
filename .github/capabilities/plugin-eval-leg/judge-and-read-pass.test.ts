// test-scope: .github/scripts/plugin-eval/compare-verdict.mjs .github/capabilities/plugin-eval-leg/judge-leg.ts .github/capabilities/plugin-eval-leg/read-pass.ts .github/capabilities/plugin-eval-leg/shared.ts .github/scripts/plugin-eval/eval-handoff.mjs .github/scripts/lib/claude-execution-log.mjs .github/scripts/plugin-eval/summarize.mjs .github/scripts/plugin-eval/emit-eval-otel.mjs .github/scripts/plugin-eval/last-messages.mjs .github/workflows/pr-run-plugin-evals-leg.yml .github/scripts/lib/github-repo-root.mjs .github/scripts/lib/step-runtime.mjs .github/scripts/plugin-eval/fixtures/captured-results.json .github/scripts/plugin-eval/fixtures/dispatched-results.json lib/publish-gate.mjs
// test-scope: plugins/evals/scripts/redact.py plugins/evals/vendor/gitleaks/gitleaks-rules.json plugins/evals/skills/plugin-eval/scripts/run-validity.py plugins/evals/skills/plugin-eval/scripts/bash_paths.py plugins/evals/skills/plugin-eval/scripts/bash_reads.py plugins/evals/skills/plugin-eval/scripts/denial_extract.py plugins/evals/skills/plugin-eval/scripts/denial_matchers.py plugins/evals/skills/plugin-eval/scripts/denial_report.py plugins/evals/skills/plugin-eval/scripts/model_id.py plugins/evals/skills/plugin-eval/scripts/denial_sandbox.py plugins/evals/skills/plugin-eval/scripts/shell_words.py plugins/evals/skills/plugin-eval/scripts/validity_case.py plugins/evals/skills/plugin-eval/scripts/validity_denials.py plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/axyiOf.jsonl
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { buildResultsList, runJudgeLeg } from "./judge-leg.ts";
import { extractValiditySummary, runReadPass } from "./read-pass.ts";
import { OPTIONS_FILE_NAME, readJsonFile, VERDICT_FILE_NAME, writeJsonFile } from "./shared.ts";

const REPO_ROOT = fileURLToPath(new URL("../../..", import.meta.url));

test("buildResultsList builds pass and suite results paths accurately", () => {
  assert.equal(buildResultsList("pass", "/tmp/pass", ""), "/tmp/pass/results.json");
  assert.equal(
    buildResultsList(
      "suite",
      "/tmp/eval-results",
      "plugins/testing\tevals\nplugins/review\tevals-selected\n",
    ),
    "/tmp/eval-results/testing/results.json\n/tmp/eval-results/review/results.json\n",
  );
});

test("runJudgeLeg runs classifier, overrides on probe handoff, writes verdict file, and fails closed on classifier error", () => {
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "judge-leg-"));
  try {
    const ghOut = path.join(work, "github-output");
    fs.writeFileSync(ghOut, "", "utf8");

    const failed = runJudgeLeg(
      { MODE: "pass", OUT: work, RUNNER_TEMP: work, GITHUB_OUTPUT: ghOut },
      () => ({ status: 1, stdout: "" }),
    );
    assert.equal(failed.exitCode, 1);
    assert.match(failed.stdout, /handoff classifier failed/u);

    const probeOverride = runJudgeLeg(
      {
        MODE: "suite",
        OUT: work,
        SUITES: "plugins/testing\tevals\n",
        LEG_RESULT: path.join(work, "leg-result.json"),
        PROBE_HANDOFF: "true",
        PROBE_REASON: "credit-stop",
        PROBE_CLASS: "credit-stop",
        RUNNER_TEMP: work,
        GITHUB_OUTPUT: ghOut,
      },
      () => ({
        status: 0,
        stdout: "handoff=false\nhandoff-reason=\nlane-class=\noutcome=success\n",
      }),
    );
    assert.equal(probeOverride.exitCode, 0);
    assert.equal(probeOverride.verdict?.handoff, true);
    assert.equal(probeOverride.verdict?.handoffReason, "credit-stop");
    assert.equal(probeOverride.verdict?.outcome, "failure");
    const stored = readJsonFile<{ handoff: boolean; handoffReason: string }>(
      path.join(work, VERDICT_FILE_NAME),
    );
    assert.equal(stored?.handoff, true);
    assert.equal(stored?.handoffReason, "credit-stop");
    const outText = fs.readFileSync(ghOut, "utf8");
    assert.match(outText, /^handoff=true$/m);
    assert.match(outText, /^leg-result=/m);
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});

test("runJudgeLeg marks failing or missing suite verdicts as failure while keeping passing suites and pass mode green", () => {
  const okClassifier = () => ({
    status: 0,
    stdout: "handoff=false\nhandoff-reason=\nlane-class=\noutcome=success\n",
  });
  const capturedPath = path.join(
    REPO_ROOT,
    ".github/scripts/plugin-eval/fixtures/captured-results.json",
  );
  const loadCapturedVariant = (score: number) => {
    const doc = JSON.parse(fs.readFileSync(capturedPath, "utf8"));
    doc.suite.ablation = "none";
    doc.suite.threshold = 1;
    doc.cases[0].aggregates.score = score;
    doc.cases[0].aggregates.delta = score;
    for (const run of doc.cases[0].arms.with) {
      run.score = score;
      run.passed = score >= doc.suite.threshold;
    }
    return doc;
  };

  const work = fs.mkdtempSync(path.join(os.tmpdir(), "judge-leg-verdict-"));
  try {
    const outDir = path.join(work, "eval-results");
    fs.mkdirSync(path.join(outDir, "multi-agent"), { recursive: true });
    const ghOut = path.join(work, "github-output");
    fs.writeFileSync(ghOut, "", "utf8");

    writeJsonFile(path.join(outDir, "multi-agent", "results.json"), loadCapturedVariant(1));
    const passSuite = runJudgeLeg(
      {
        MODE: "suite",
        OUT: outDir,
        SUITES: "plugins/multi-agent\tevals\n",
        RUNNER_TEMP: work,
        GITHUB_OUTPUT: ghOut,
      },
      okClassifier,
    );
    assert.equal(passSuite.exitCode, 0);
    assert.equal(passSuite.verdict?.outcome, "success");
    assert.equal(passSuite.verdict?.laneClass, "");

    writeJsonFile(path.join(outDir, "multi-agent", "results.json"), loadCapturedVariant(0.17));
    const failSuite = runJudgeLeg(
      {
        MODE: "suite",
        OUT: outDir,
        SUITES: "plugins/multi-agent\tevals\n",
        RUNNER_TEMP: work,
        GITHUB_OUTPUT: ghOut,
      },
      okClassifier,
    );
    assert.equal(failSuite.exitCode, 0);
    assert.equal(failSuite.verdict?.handoff, false);
    assert.equal(failSuite.verdict?.outcome, "failure");
    assert.equal(failSuite.verdict?.laneClass, "eval-verdict");
    const stored = readJsonFile<{ outcome: string; laneClass: string }>(
      path.join(work, VERDICT_FILE_NAME),
    );
    assert.equal(stored?.outcome, "failure");
    assert.equal(stored?.laneClass, "eval-verdict");

    const passMode = runJudgeLeg(
      {
        MODE: "pass",
        OUT: path.join(outDir, "multi-agent"),
        RUNNER_TEMP: work,
        GITHUB_OUTPUT: ghOut,
      },
      okClassifier,
    );
    assert.equal(passMode.verdict?.outcome, "success");

    writeJsonFile(path.join(work, OPTIONS_FILE_NAME), {
      eventName: "workflow_dispatch",
      calibrate: true,
    });
    const calibrateSuite = runJudgeLeg(
      {
        MODE: "suite",
        OUT: outDir,
        SUITES: "plugins/multi-agent\tevals\n",
        RUNNER_TEMP: work,
        GITHUB_OUTPUT: ghOut,
      },
      okClassifier,
    );
    assert.equal(calibrateSuite.verdict?.outcome, "success");
    fs.rmSync(path.join(work, OPTIONS_FILE_NAME));

    fs.rmSync(path.join(outDir, "multi-agent", "results.json"));
    const missingSuite = runJudgeLeg(
      {
        MODE: "suite",
        OUT: outDir,
        SUITES: "plugins/multi-agent\tevals\n",
        RUNNER_TEMP: work,
        GITHUB_OUTPUT: ghOut,
      },
      okClassifier,
    );
    assert.equal(missingSuite.verdict?.outcome, "failure");
    assert.equal(missingSuite.verdict?.laneClass, "eval-verdict");
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
});

test("extractValiditySummary retains matching bash ran line and final verdict line", () => {
  assert.equal(
    extractValiditySummary("details line\nbash ran: with 2 of 3, without 0 of 3\nverdict: VALID\n"),
    "bash ran: with 2 of 3, without 0 of 3\nverdict: VALID\n",
  );
  assert.equal(
    extractValiditySummary("some header\nnot bash ran\nverdict: INVALID\n"),
    "verdict: INVALID\n",
  );
});

test("runReadPass stages results, writes manifest verifiable by sha256sum, and includes last-messages only for eval-compare", () => {
  const capturedTrace = path.join(
    REPO_ROOT,
    "plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/axyiOf.jsonl",
  );
  const fixturePath = path.join(
    REPO_ROOT,
    ".github/scripts/plugin-eval/fixtures/dispatched-results.json",
  );
  const reply = "read-pass-ts-fixture-reply";

  for (const lane of ["eval-compare", "eval-hill-climb-pass"]) {
    const work = fs.mkdtempSync(path.join(os.tmpdir(), "read-pass-"));
    try {
      const outDir = path.join(work, "pass");
      const stageDir = path.join(work, "upload");
      const ghOut = path.join(work, "github-output");
      fs.mkdirSync(path.join(outDir, "run"), { recursive: true });
      fs.writeFileSync(ghOut, "", "utf8");

      const doc = JSON.parse(fs.readFileSync(fixturePath, "utf8"));
      const traceLines = fs
        .readFileSync(capturedTrace, "utf8")
        .trim()
        .split("\n")
        .map((line) => JSON.parse(line));
      traceLines[traceLines.length - 1].result = reply;
      const tracePath = path.join(outDir, "run/with-trace.jsonl");
      fs.writeFileSync(
        tracePath,
        traceLines.map((line) => JSON.stringify(line)).join("\n"),
        "utf8",
      );
      doc.cases[0].arms.with[0].tracePath = tracePath;
      doc.cases[0].arms.without[0].tracePath = path.join(outDir, "run/missing/trace.jsonl");
      fs.writeFileSync(path.join(outDir, "results.json"), JSON.stringify(doc), "utf8");

      const res = runReadPass({
        OUT: outDir,
        STAGE: stageDir,
        PLUGIN: "testing",
        PASS: "a",
        LANE: lane,
        GITHUB_OUTPUT: ghOut,
        BASE_DIR: REPO_ROOT,
      });
      assert.equal(res.exitCode, 0, res.stdout);
      assert.ok(!res.stdout.includes(reply), `${lane} prints no reply`);
      assert.match(res.manifestSha256 ?? "", /^[0-9a-f]{64}$/u);
      assert.match(
        fs.readFileSync(ghOut, "utf8"),
        new RegExp(`^manifest-sha256=${res.manifestSha256}$`, "m"),
      );

      const verify = spawnSync("sha256sum", ["--check", "--strict", "--quiet", "manifest.sha256"], {
        cwd: stageDir,
        encoding: "utf8",
      });
      assert.equal(verify.status, 0, verify.stderr);

      const hasReplies = fs.existsSync(path.join(stageDir, "last-messages.jsonl"));
      assert.equal(hasReplies, lane === "eval-compare", lane);
    } finally {
      fs.rmSync(work, { recursive: true, force: true });
    }
  }

  for (const [runs, want] of [
    ["1", "3"],
    ["5", "5"],
    ["7", "3"],
  ]) {
    const work = fs.mkdtempSync(path.join(os.tmpdir(), "read-pass-runs-"));
    try {
      fs.writeFileSync(path.join(work, "results.json"), "{}", "utf8");
      fs.writeFileSync(path.join(work, OPTIONS_FILE_NAME), JSON.stringify({ runs }), "utf8");
      const calls: (readonly string[])[] = [];
      runReadPass(
        { OUT: work, STAGE: path.join(work, "upload"), RUNNER_TEMP: work, BASE_DIR: REPO_ROOT },
        (_command, args) => {
          calls.push(args);
          return { status: 0, stdout: "verdict: VALID\n" };
        },
      );
      const validity = calls.find((args) => args[0]?.endsWith("run-validity.py")) ?? [];
      assert.equal(validity[validity.indexOf("--runs") + 1], want, `runs=${runs}`);
    } finally {
      fs.rmSync(work, { recursive: true, force: true });
    }
  }

  const decides = (passes: number, lane: string, probes: boolean, verdict = "verdict: VALID\n") => {
    const work = fs.mkdtempSync(path.join(os.tmpdir(), "read-pass-decides-"));
    try {
      const rows = [0, 1, 2].map((run) => ({
        score: run < passes ? 1 : 0,
        graders: [{ name: "g1", passed: run < passes }],
      }));
      fs.writeFileSync(
        path.join(work, "results.json"),
        JSON.stringify({
          claudeVersion: "2.1.357",
          suite: { modelOverride: "sonnet", judgeModel: "opus" },
          cases: [{ name: "c1", arms: { with: rows } }],
        }),
        "utf8",
      );
      fs.writeFileSync(path.join(work, OPTIONS_FILE_NAME), JSON.stringify({ probes }), "utf8");
      const output = path.join(work, "output");
      runReadPass(
        {
          OUT: work,
          STAGE: path.join(work, "upload"),
          LANE: lane,
          RUNNER_TEMP: work,
          BASE_DIR: REPO_ROOT,
          GITHUB_OUTPUT: output,
        },
        () => ({ status: 0, stdout: verdict }),
      );
      return /^decides=(.*)$/mu.exec(fs.readFileSync(output, "utf8"))?.[1];
    } finally {
      fs.rmSync(work, { recursive: true, force: true });
    }
  };
  assert.equal(decides(2, "eval-compare", false), "true");
  assert.equal(decides(1, "eval-compare", false), "false");
  assert.equal(decides(3, "eval-compare", true), "false", "a probes compare always runs both arms");
  assert.equal(decides(3, "eval-compare", false, "verdict: INVALID (denied)\n"), "false");
  assert.equal(decides(3, "eval-hill-climb-pass", false), "false");

  const emptyWork = fs.mkdtempSync(path.join(os.tmpdir(), "read-pass-missing-"));
  try {
    const missing = runReadPass({
      OUT: path.join(emptyWork, "pass"),
      STAGE: path.join(emptyWork, "upload"),
      PASS: "b",
      BASE_DIR: REPO_ROOT,
    });
    assert.equal(missing.exitCode, 1);
    assert.match(missing.stdout, /pass b wrote no result/u);
  } finally {
    fs.rmSync(emptyWork, { recursive: true, force: true });
  }
});
