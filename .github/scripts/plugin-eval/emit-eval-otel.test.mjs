// test-scope: .github/scripts/plugin-eval/emit-eval-otel.mjs .github/workflows/pr-run-plugin-evals-leg.yml
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { buildEvalTelemetryRecord, writeEvalTelemetry } from "./emit-eval-otel.mjs";

const SCRIPT = fileURLToPath(new URL("./emit-eval-otel.mjs", import.meta.url));

test("emits a standard lane-outcome record from suite results.json and trace usage", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-suite-"));
  try {
    const suiteDir = join(work, "eval-results/testing");
    mkdirSync(suiteDir, { recursive: true });
    const tracePath = join(suiteDir, "trace-1.jsonl");
    writeFileSync(
      tracePath,
      [
        JSON.stringify({ type: "system", subtype: "init", model: "claude-sonnet-5-5" }),
        JSON.stringify({
          type: "result",
          subtype: "success",
          usage: { input_tokens: 1200, output_tokens: 340, cache_read_input_tokens: 5600 },
        }),
      ].join("\n"),
    );
    writeFileSync(
      join(suiteDir, "results.json"),
      JSON.stringify({
        schemaVersion: 1,
        costUsd: 0.425,
        durationSeconds: 31.4,
        suite: { ablation: "none", judgeModel: "claude-sonnet-5-5" },
        cases: [
          {
            name: "c1",
            arms: {
              with: [{ costUsd: 0.425, judgeCostUsd: 0.08, durationSeconds: 31.4, turns: 6, tracePath }],
            },
          },
        ],
      }),
    );

    const outFile = join(work, "factory-otel-evals/telemetry.jsonl");
    const fixedNow = new Date("2026-12-10T01:02:03.000Z");
    const record = writeEvalTelemetry(
      {
        MODE: "suite",
        LEG: "key",
        JOB_ID: "run-eval",
        SUITES: "plugins/testing\tevals\n",
        OUT: join(work, "eval-results"),
        OUT_FILE: outFile,
        OUTCOME: "success",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "48100",
        RUN_ATTEMPT: "2",
        REPOSITORY: "melodic-software/claude-code-plugins",
      },
      fixedNow,
    );

    const lines = readFileSync(outFile, "utf8").trim().split("\n");
    assert.equal(lines.length, 1);
    const parsed = JSON.parse(lines[0]);
    assert.deepEqual(parsed, record);
    assert.equal(parsed.schemaVersion, 1);
    assert.equal(parsed.kind, "lane-outcome");
    assert.equal(parsed.lane, "plugin-eval");
    assert.equal(parsed.stage, "evals");
    assert.equal(parsed.legId, "suite-key");
    assert.equal(parsed.outcome, "success");
    assert.equal(parsed.costUsd, 0.425);
    assert.equal(parsed.durationMs, 31400);
    assert.equal(parsed.turns, 6);
    assert.deepEqual(parsed.usage, { input: 1200, output: 340, cacheRead: 5600 });
    assert.deepEqual(parsed.models, ["claude-sonnet-5-5"]);
    assert.deepEqual(parsed.credential, {
      role: "EVALS",
      kind: "api-key",
      secret: "EVALS_CLAUDE_API_KEY",
    });
    assert.equal(parsed.runId, 48100);
    assert.equal(parsed.runAttempt, 2);
    assert.match(parsed.traceId, /^[0-9a-f]{32}$/);
    assert.match(parsed.spanId, /^[0-9a-f]{16}$/);
    assert.equal(parsed.recordedAt, "2026-12-10T01:02:03.000Z");
    assert.equal(parsed.repository, "melodic-software/claude-code-plugins");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("falls back to aggregate-result.json and per-run cost/duration without double-counting judgeCostUsd", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-pass-"));
  try {
    const passDir = join(work, "pass");
    mkdirSync(passDir, { recursive: true });
    const traceA = join(passDir, "a.jsonl");
    writeFileSync(
      traceA,
      [
        JSON.stringify({ type: "system", subtype: "init", model: "claude-opus-5-5" }),
        JSON.stringify({
          type: "assistant",
          message: { usage: { input_tokens: 500, output_tokens: 100, cache_read_input_tokens: 900 } },
        }),
        JSON.stringify({
          type: "assistant",
          message: { usage: { input_tokens: 200, output_tokens: 50, cache_read_input_tokens: 100 } },
        }),
      ].join("\n"),
    );
    writeFileSync(
      join(passDir, "aggregate-result.json"),
      JSON.stringify({
        schemaVersion: 1,
        cases: [
          {
            name: "c1",
            arms: {
              with: [
                { costUsd: 0.15, judgeCostUsd: 0.04, durationSeconds: 12, turns: 4, tracePath: "a.jsonl" },
                { costUsd: 0.25, judgeCostUsd: 0.06, durationSeconds: 18, turns: 5 },
              ],
            },
          },
        ],
      }),
    );

    const rec = buildEvalTelemetryRecord(
      {
        MODE: "pass",
        PASS: "compare-before",
        LEG: "subscription",
        JOB_ID: "run-eval-subscription",
        OUT: passDir,
        OUTCOME: "success",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "9001",
        RUN_ATTEMPT: "1",
      },
      new Date("2026-12-10T02:00:00.000Z"),
    );

    assert.equal(rec.legId, "compare-before-subscription");
    assert.equal(rec.costUsd, 0.4);
    assert.equal(rec.durationMs, 30000);
    assert.equal(rec.turns, 9);
    assert.deepEqual(rec.usage, { input: 700, output: 150, cacheRead: 1000 });
    assert.deepEqual(rec.models, ["claude-sonnet-5-5", "claude-opus-5-5"]);
    assert.deepEqual(rec.credential, {
      role: "EVALS",
      kind: "oauth-token",
      secret: "EVALS_CLAUDE_CODE_OAUTH_TOKEN",
    });
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("records zero cost and failureClass when results.json is absent, and CLI exits non-zero without OUT_FILE", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-miss-"));
  try {
    const outFile = join(work, "otel/telemetry.jsonl");
    const okRun = spawnSync(process.execPath, [SCRIPT], {
      env: {
        PATH: process.env.PATH,
        MODE: "suite",
        LEG: "key",
        OUT: join(work, "missing"),
        SUITES: "plugins/demo\tevals\n",
        OUT_FILE: outFile,
        OUTCOME: "failure",
        FAILURE_CLASS: "credit-stop",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "77",
        RUN_ATTEMPT: "1",
      },
      encoding: "utf8",
    });
    assert.equal(okRun.status, 0, okRun.stderr);
    const parsed = JSON.parse(readFileSync(outFile, "utf8").trim());
    assert.equal(parsed.outcome, "failure");
    assert.equal(parsed.failureClass, "credit-stop");
    assert.equal(parsed.costUsd, 0);
    assert.equal(parsed.durationMs, 0);
    assert.deepEqual(parsed.usage, { input: 0, output: 0, cacheRead: 0 });

    const badRun = spawnSync(process.execPath, [SCRIPT], {
      env: { PATH: process.env.PATH, MODE: "suite", LEG: "key" },
      encoding: "utf8",
    });
    assert.equal(badRun.status, 1);
    assert.match(badRun.stderr, /OUT_FILE is required/);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});
