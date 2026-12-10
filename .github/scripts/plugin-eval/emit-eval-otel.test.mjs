// test-scope: .github/scripts/plugin-eval/emit-eval-otel.mjs .github/scripts/plugin-eval/fixtures/captured-results.json .github/workflows/pr-run-plugin-evals-leg.yml
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { buildEvalSpanRecord, buildEvalTelemetryRecord, writeEvalTelemetry } from "./emit-eval-otel.mjs";

const SCRIPT = fileURLToPath(new URL("./emit-eval-otel.mjs", import.meta.url));
const CAPTURED_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/captured-results.json", import.meta.url), "utf8"),
);

function cloneCaptured() {
  return structuredClone(CAPTURED_FIXTURE);
}

test("emits paired OTLP resourceSpans and lane-outcome records with cacheCreation and matching traceId/spanId", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-suite-"));
  try {
    const suiteDir = join(work, "eval-results/multi-agent");
    mkdirSync(suiteDir, { recursive: true });
    const tracePath = join(suiteDir, "trace-1.jsonl");
    writeFileSync(
      tracePath,
      [
        JSON.stringify({ type: "system", subtype: "init", model: "claude-sonnet-5-5" }),
        JSON.stringify({ type: "assistant", message: { stop_reason: "end_turn" } }),
        JSON.stringify({
          type: "result",
          subtype: "success",
          usage: {
            input_tokens: 1200,
            output_tokens: 340,
            cache_read_input_tokens: 5600,
            cache_creation_input_tokens: 890,
          },
        }),
      ].join("\n"),
    );

    const captured = cloneCaptured();
    captured.cases[0].arms.with[0].tracePath = tracePath;
    writeFileSync(join(suiteDir, "results.json"), JSON.stringify(captured));

    const outFile = join(work, "factory-otel-evals/telemetry.jsonl");
    const fixedNow = new Date("2026-12-10T01:02:03.000Z");
    const record = writeEvalTelemetry(
      {
        MODE: "suite",
        LEG: "key",
        JOB_ID: "run-eval",
        SUITES: "plugins/multi-agent\tevals-selected\n",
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
    assert.equal(lines.length, 2);
    const spanDoc = JSON.parse(lines[0]);
    const parsed = JSON.parse(lines[1]);
    assert.deepEqual(parsed, record);
    assert.deepEqual(spanDoc, buildEvalSpanRecord(record, fixedNow));
    assert.equal(parsed.schemaVersion, 1);
    assert.equal(parsed.kind, "lane-outcome");
    assert.equal(parsed.lane, "plugin-eval");
    assert.equal(parsed.stage, "evals");
    assert.equal(parsed.legId, "suite-key");
    assert.equal(parsed.outcome, "success");
    assert.equal(parsed.stopReason, "end_turn");
    assert.equal(parsed.costUsd, 0.838009);
    assert.equal(parsed.durationMs, 122000);
    assert.equal(parsed.turns, 32);
    assert.deepEqual(parsed.usage, { input: 1200, output: 340, cacheRead: 5600, cacheCreation: 890 });
    assert.deepEqual(parsed.models, ["claude-sonnet-5-5", "claude-opus-5-5"]);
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

    const span = spanDoc.resourceSpans[0].scopeSpans[0].spans[0];
    assert.equal(span.traceId, parsed.traceId);
    assert.equal(span.spanId, parsed.spanId);
    assert.equal(span.name, "factory.evals.plugin-eval");
    assert.equal(span.status.code, 1);
    const attrMap = Object.fromEntries(
      span.attributes.map((a) => [a.key, a.value.stringValue ?? a.value.intValue ?? a.value.doubleValue ?? a.value.boolValue]),
    );
    assert.equal(attrMap["cicd.pipeline.name"], "plugin-eval");
    assert.equal(attrMap["cicd.pipeline.task.name"], "plugin-eval");
    assert.equal(attrMap["cicd.pipeline.stage"], "evals");
    assert.equal(attrMap["cicd.pipeline.task.run.result"], "success");
    assert.equal(attrMap["factory.credential.name"], "EVALS_CLAUDE_API_KEY");
    assert.equal(attrMap["gen_ai.response.finish_reason"], "end_turn");
    assert.equal(attrMap["gen_ai.usage.cache_creation.input_tokens"], "890");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("aggregates modelUsage across subagents including cacheCreationInputTokens without double-counting", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-model-usage-"));
  try {
    const suiteDir = join(work, "eval-results/multi-agent");
    mkdirSync(suiteDir, { recursive: true });
    const traceWithSubagent = join(suiteDir, "trace-subagent.jsonl");
    writeFileSync(
      traceWithSubagent,
      [
        JSON.stringify({ type: "system", subtype: "init", model: "claude-sonnet-5-5" }),
        JSON.stringify({
          type: "result",
          subtype: "success",
          usage: {
            input_tokens: 900,
            output_tokens: 200,
            cache_read_input_tokens: 4000,
            cache_creation_input_tokens: 600,
          },
          modelUsage: {
            "claude-sonnet-5-5": {
              inputTokens: 900,
              outputTokens: 200,
              cacheReadInputTokens: 4000,
              cacheCreationInputTokens: 600,
              costUSD: 0.08,
            },
            "claude-opus-5-5": {
              inputTokens: 300,
              outputTokens: 150,
              cacheReadInputTokens: 1000,
              cacheCreationTokens: 250,
              costUSD: 0.04,
            },
          },
        }),
      ].join("\n"),
    );
    const traceFallback = join(suiteDir, "trace-fallback.jsonl");
    writeFileSync(
      traceFallback,
      [
        JSON.stringify({ type: "system", subtype: "init", model: "claude-sonnet-5-5" }),
        JSON.stringify({
          type: "result",
          subtype: "success",
          usage: {
            input_tokens: 50,
            output_tokens: 25,
            cache_read_input_tokens: 100,
            cache_creation_input_tokens: 40,
          },
          modelUsage: { "claude-sonnet-5-5": {} },
        }),
      ].join("\n"),
    );

    const captured = cloneCaptured();
    captured.suite.judgeModel = "claude-sonnet-5-5";
    captured.cases[0].arms.with = captured.cases[0].arms.with.slice(0, 2);
    captured.cases[0].arms.with[0].tracePath = traceWithSubagent;
    captured.cases[0].arms.with[1].tracePath = traceFallback;
    captured.cases[0].arms.without = [];
    writeFileSync(join(suiteDir, "results.json"), JSON.stringify(captured));

    const rec = buildEvalTelemetryRecord(
      {
        MODE: "suite",
        LEG: "key",
        SUITES: "plugins/multi-agent\tevals-selected\n",
        OUT: join(work, "eval-results"),
        OUTCOME: "success",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "48200",
        RUN_ATTEMPT: "1",
      },
      new Date("2026-12-10T01:30:00.000Z"),
    );

    assert.deepEqual(rec.usage, { input: 1250, output: 375, cacheRead: 5100, cacheCreation: 890 });
    assert.deepEqual(rec.models, ["claude-sonnet-5-5", "claude-opus-5-5"]);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("passes through LANE, maxTurns, handoff, handoffReason, fallbackReason, and stopReason on pass runs", () => {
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
          message: {
            usage: { input_tokens: 500, output_tokens: 100, cache_read_input_tokens: 900, cache_creation_input_tokens: 120 },
          },
        }),
        JSON.stringify({
          type: "assistant",
          message: {
            usage: { input_tokens: 200, output_tokens: 50, cache_read_input_tokens: 100, cache_creation_input_tokens: 30 },
          },
        }),
      ].join("\n"),
    );

    const captured = cloneCaptured();
    delete captured.costUsd;
    delete captured.durationSeconds;
    captured.suite.judgeModel = "claude-sonnet-5-5";
    captured.cases[0].arms.with = captured.cases[0].arms.with.slice(0, 2);
    captured.cases[0].arms.with[0].judgeCostUsd = 0.04;
    captured.cases[0].arms.with[0].tracePath = "a.jsonl";
    captured.cases[0].arms.with[1].judgeCostUsd = 0.06;
    captured.cases[0].arms.without = [];
    writeFileSync(join(passDir, "aggregate-result.json"), JSON.stringify(captured));

    const rec = buildEvalTelemetryRecord(
      {
        MODE: "pass",
        PASS: "compare-before",
        LANE: "eval-compare",
        LEG: "subscription",
        JOB_ID: "run-eval-subscription",
        OUT: passDir,
        OUTCOME: "success",
        MAX_TURNS: "40",
        HANDOFF: "false",
        FALLBACK_REASON: "credit-stop",
        STOP_REASON: "end_turn",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "9001",
        RUN_ATTEMPT: "1",
      },
      new Date("2026-12-10T02:00:00.000Z"),
    );

    const expectedCost = Number(
      (CAPTURED_FIXTURE.cases[0].arms.with[0].costUsd + CAPTURED_FIXTURE.cases[0].arms.with[1].costUsd).toFixed(6),
    );
    assert.equal(rec.lane, "eval-compare");
    assert.equal(rec.legId, "compare-before-subscription");
    assert.equal(rec.maxTurns, 40);
    assert.equal(rec.handoff, false);
    assert.equal(rec.fallbackReason, "credit-stop");
    assert.equal(rec.stopReason, "end_turn");
    assert.equal(rec.costUsd, expectedCost);
    assert.equal(rec.durationMs, 29000);
    assert.equal(rec.turns, 10);
    assert.deepEqual(rec.usage, { input: 700, output: 150, cacheRead: 1000, cacheCreation: 150 });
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

test("records zero cost, failureClass, handoff, error OTLP span when results.json is absent, and CLI exits non-zero without OUT_FILE", () => {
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
        HANDOFF: "true",
        HANDOFF_REASON: "credit-stop",
        STOP_REASON: "error_max_turns",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "77",
        RUN_ATTEMPT: "1",
      },
      encoding: "utf8",
    });
    assert.equal(okRun.status, 0, okRun.stderr);
    const lines = readFileSync(outFile, "utf8").trim().split("\n");
    assert.equal(lines.length, 2);
    const spanDoc = JSON.parse(lines[0]);
    const parsed = JSON.parse(lines[1]);
    assert.equal(spanDoc.resourceSpans[0].scopeSpans[0].spans[0].status.code, 2);
    assert.equal(spanDoc.resourceSpans[0].scopeSpans[0].spans[0].traceId, parsed.traceId);
    assert.equal(spanDoc.resourceSpans[0].scopeSpans[0].spans[0].spanId, parsed.spanId);
    assert.equal(parsed.outcome, "failure");
    assert.equal(parsed.failureClass, "credit-stop");
    assert.equal(parsed.handoff, true);
    assert.equal(parsed.handoffReason, "credit-stop");
    assert.equal(parsed.stopReason, "error_max_turns");
    assert.equal(parsed.costUsd, 0);
    assert.equal(parsed.durationMs, 0);
    assert.deepEqual(parsed.usage, { input: 0, output: 0, cacheRead: 0, cacheCreation: 0 });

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
