// test-scope: .github/scripts/plugin-eval/emit-eval-otel.mjs .github/scripts/plugin-eval/eval-handoff.mjs .github/scripts/lib/claude-execution-log.mjs .github/scripts/plugin-eval/run-plugin-eval.sh .github/scripts/plugin-eval/run-pass.sh .github/scripts/lib/step-runtime.mjs .github/capabilities/package.json .github/capabilities/plugin-eval-leg/prepare-telemetry.ts .github/capabilities/plugin-eval-leg/shared.ts .github/scripts/plugin-eval/fixtures/captured-results.json .github/scripts/plugin-eval/fixtures/dispatched-results.json .github/workflows/pr-run-plugin-evals-leg.yml plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  copyFileSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { REPO_ROOT_URL } from "../lib/github-test-helpers.mjs";
import {
  buildEvalSpanRecord,
  buildEvalTelemetryRecord,
  writeEvalTelemetry,
} from "./emit-eval-otel.mjs";

const SCRIPT = fileURLToPath(new URL("./emit-eval-otel.mjs", import.meta.url));
const REPO_ROOT = REPO_ROOT_URL;
const CAPTURED_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/captured-results.json", import.meta.url), "utf8"),
);
const DISPATCHED_FIXTURE = JSON.parse(
  readFileSync(new URL("./fixtures/dispatched-results.json", import.meta.url), "utf8"),
);
const CAPTURED_CLAUDE_RESULT = JSON.parse(
  readFileSync(
    new URL(
      "plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json",
      REPO_ROOT,
    ),
    "utf8",
  ),
);
const CAPTURED_JUDGE_RESULT = JSON.parse(
  readFileSync(
    new URL(
      "plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json",
      REPO_ROOT,
    ),
    "utf8",
  ),
);
const CAPTURED_EVAL_TRACE = fileURLToPath(
  new URL(
    "plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl",
    REPO_ROOT,
  ),
);

function cloneCaptured() {
  return structuredClone(CAPTURED_FIXTURE);
}

test("emits paired OTLP resourceSpans and lane-outcome records with cases[].maxTurns and captured Claude usage", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-suite-"));
  try {
    const suiteDir = join(work, "eval-results/multi-agent");
    mkdirSync(suiteDir, { recursive: true });
    const tracePath = join(suiteDir, "trace-1.jsonl");
    writeFileSync(tracePath, `${JSON.stringify(CAPTURED_CLAUDE_RESULT)}\n`);

    const captured = cloneCaptured();
    captured.cases[0].arms.with[0].tracePath = tracePath;
    writeFileSync(join(suiteDir, "results.json"), JSON.stringify(captured));

    const outFile = join(work, "automation-otel-evals/telemetry.jsonl");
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
    assert.equal(parsed.effort, "unset");
    assert.equal(parsed.stopReason, "end_turn");
    assert.equal(parsed.maxTurns, 15);
    assert.equal(parsed.costUsd, 0.838009);
    assert.equal(parsed.durationMs, 122000);
    assert.equal(parsed.turns, 32);
    assert.deepEqual(parsed.usage, { input: 2, output: 4, cacheRead: 0, cacheCreation: 98015 });
    assert.deepEqual(parsed.models, ["claude-sonnet-5-5", "claude-opus-5-5", "claude-haiku-5-5"]);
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
    assert.equal(span.name, "automation.evals.plugin-eval");
    assert.equal(span.status.code, 1);
    const attrMap = Object.fromEntries(
      span.attributes.map((a) => [
        a.key,
        a.value.stringValue ?? a.value.intValue ?? a.value.doubleValue ?? a.value.boolValue,
      ]),
    );
    assert.equal(attrMap["cicd.pipeline.name"], "plugin-eval");
    assert.equal(attrMap["cicd.pipeline.task.name"], "plugin-eval");
    assert.equal(attrMap["cicd.pipeline.stage"], "evals");
    assert.equal(attrMap["cicd.pipeline.task.run.result"], "success");
    assert.equal(attrMap["automation.credential.name"], "EVALS_CLAUDE_API_KEY");
    assert.equal(attrMap["gen_ai.request.effort"], "unset");
    assert.equal(attrMap["gen_ai.response.finish_reason"], "end_turn");
    assert.equal(attrMap["gen_ai.usage.cache_creation.input_tokens"], "98015");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("sends the models from the result, and the job's own only when there is no result", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-models-"));
  try {
    const captured = cloneCaptured();
    captured.cases = [];
    const env = {
      MODE: "pass",
      OUT: work,
      OUTCOME: "success",
      EVAL_MODEL: "claude-haiku-5-5",
      EVAL_JUDGE_MODEL: "claude-fable-5-2",
      RUN_ID: "1",
    };
    assert.deepEqual(buildEvalTelemetryRecord(env).models, [
      "claude-haiku-5-5",
      "claude-fable-5-2",
    ]);
    writeFileSync(join(work, "aggregate-result.json"), JSON.stringify(captured));
    assert.deepEqual(buildEvalTelemetryRecord(env).models, [
      "claude-sonnet-5-5",
      "claude-opus-5-5",
    ]);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("aggregates modelUsage across captured multi-model results and resolves differing cases[].maxTurns", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-model-usage-"));
  try {
    const suiteA = join(work, "eval-results/multi-agent");
    const suiteB = join(work, "eval-results/wizard");
    mkdirSync(suiteA, { recursive: true });
    mkdirSync(suiteB, { recursive: true });

    const combinedResult = structuredClone(CAPTURED_CLAUDE_RESULT);
    combinedResult.modelUsage = {
      ...CAPTURED_CLAUDE_RESULT.modelUsage,
      ...CAPTURED_JUDGE_RESULT.modelUsage,
    };
    const traceMultiModel = join(suiteA, "trace-multi.jsonl");
    writeFileSync(traceMultiModel, `${JSON.stringify(combinedResult)}\n`);

    const fallbackResult = structuredClone(CAPTURED_JUDGE_RESULT);
    fallbackResult.modelUsage = { "claude-opus-5-5": {} };
    const traceFallback = join(suiteA, "trace-fallback.jsonl");
    writeFileSync(traceFallback, `${JSON.stringify(fallbackResult)}\n`);

    const captured = cloneCaptured();
    captured.suite.judgeModel = "claude-sonnet-5-5";
    captured.cases[0].arms.with = captured.cases[0].arms.with.slice(0, 2);
    captured.cases[0].arms.with[0].tracePath = traceMultiModel;
    captured.cases[0].arms.with[1].tracePath = traceFallback;
    captured.cases[0].arms.without = [];
    writeFileSync(join(suiteA, "results.json"), JSON.stringify(captured));

    const dispatched = structuredClone(DISPATCHED_FIXTURE);
    writeFileSync(join(suiteB, "results.json"), JSON.stringify(dispatched));

    const rec = buildEvalTelemetryRecord(
      {
        MODE: "suite",
        LEG: "key",
        SUITES: "plugins/multi-agent\tevals-selected\nplugins/wizard\tevals-selected\n",
        OUT: join(work, "eval-results"),
        OUTCOME: "success",
        EVAL_MODEL: "claude-sonnet-5-5",
        EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
        RUN_ID: "48200",
        RUN_ATTEMPT: "1",
      },
      new Date("2026-12-10T01:30:00.000Z"),
    );

    assert.deepEqual(rec.usage, {
      input: 2 + 2 + 2,
      output: 4 + 676 + 676,
      cacheRead: 0 + 4544 + 4544,
      cacheCreation: 98015 + 2015 + 2015,
    });
    assert.deepEqual(rec.models, ["claude-sonnet-5-5", "claude-haiku-5-5", "claude-opus-5-5"]);
    assert.equal(rec.maxTurns, 25);
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("reads captured assistant-level eval trace usage and supports LANE and MAX_TURNS overrides on pass runs", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-pass-"));
  try {
    const passDir = join(work, "pass");
    mkdirSync(passDir, { recursive: true });
    copyFileSync(CAPTURED_EVAL_TRACE, join(passDir, "IF6xuu.jsonl"));

    const captured = cloneCaptured();
    delete captured.costUsd;
    delete captured.durationSeconds;
    captured.suite.judgeModel = "claude-sonnet-5-5";
    captured.cases[0].arms.with = captured.cases[0].arms.with.slice(0, 2);
    captured.cases[0].arms.with[0].judgeCostUsd = 0.04;
    captured.cases[0].arms.with[0].tracePath = "IF6xuu.jsonl";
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
      (
        CAPTURED_FIXTURE.cases[0].arms.with[0].costUsd +
        CAPTURED_FIXTURE.cases[0].arms.with[1].costUsd
      ).toFixed(6),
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
    assert.deepEqual(rec.usage, { input: 2, output: 17, cacheRead: 6696, cacheCreation: 414 });
    assert.deepEqual(rec.models, ["claude-sonnet-5-5", "claude-opus-5-5"]);
    assert.deepEqual(rec.credential, {
      role: "EVALS",
      kind: "oauth-token",
      secret: "EVALS_CLAUDE_CODE_OAUTH_TOKEN",
    });

    const fromCaseCap = buildEvalTelemetryRecord(
      {
        MODE: "pass",
        PASS: "compare-before",
        LEG: "subscription",
        OUT: passDir,
        OUTCOME: "success",
        RUN_ID: "9001",
        RUN_ATTEMPT: "1",
      },
      new Date("2026-12-10T02:00:00.000Z"),
    );
    assert.equal(fromCaseCap.maxTurns, 15);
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

test("usage takes the first non-null alias, rounds fractions and sums runs over their traces", () => {
  const work = mkdtempSync(join(tmpdir(), "eval-otel-usage-"));
  try {
    const file = join(work, "results.json");
    const usageOf = (doc) => {
      writeFileSync(file, JSON.stringify(doc));
      return buildEvalTelemetryRecord({ RESULTS: file }).usage;
    };
    assert.deepEqual(
      usageOf({
        usage: {
          input: null,
          input_tokens: 1.6,
          outputTokens: 2,
          cacheReadTokens: 3,
          cacheCreation: -1,
        },
      }),
      {
        input: 2,
        output: 2,
        cacheRead: 3,
        cacheCreation: 0,
      },
    );
    writeFileSync(
      join(work, "trace.jsonl"),
      `${JSON.stringify({ type: "result", usage: { input_tokens: 5, cache_creation_input_tokens: 7 } })}\n`,
    );
    const runs = {
      with: [{ usage: { output: 4 } }],
      without: [{ tracePath: "trace.jsonl" }],
      bad: null,
    };
    assert.deepEqual(usageOf({ cases: [{ arms: runs }, null] }), {
      input: 5,
      output: 4,
      cacheRead: 0,
      cacheCreation: 7,
    });
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("records effort with CLAUDE_CODE_EFFORT_LEVEL env-first, EFFORT option, and producer-written effort files", async () => {
  const { resolveTelemetryFields } = await import(
    "../../capabilities/plugin-eval-leg/prepare-telemetry.ts"
  );
  const { resolveLegOptions } = await import(
    "../../capabilities/plugin-eval-leg/resolve-options.ts"
  );
  const work = mkdtempSync(join(tmpdir(), "eval-otel-effort-"));
  try {
    const binDir = join(work, "bin");
    const homeDir = join(work, "home");
    const outDir = join(work, "eval-results");
    const passDir = join(work, "pass");
    const runnerTemp = join(work, "runner");
    mkdirSync(binDir, { recursive: true });
    mkdirSync(homeDir, { recursive: true });
    mkdirSync(runnerTemp, { recursive: true });
    const claudeStub = join(binDir, "claude");
    writeFileSync(
      claudeStub,
      `#!/usr/bin/env bash
while (($# > 0)); do
  if [[ "$1" == "--json" ]]; then
    printf '%s\\n' '{}' >"$2"
    shift 2
  else
    shift
  fi
done
exit 0
`,
    );
    chmodSync(claudeStub, 0o755);

    const suiteProduced = spawnSync(
      "bash",
      [fileURLToPath(new URL("./run-plugin-eval.sh", import.meta.url))],
      {
        env: {
          PATH: `${binDir}:${process.env.PATH}`,
          HOME: homeDir,
          MAX_COST: "5",
          DISPATCH: "true",
          MODEL: "",
          EFFORT: "high",
          EVAL_MODEL: "claude-sonnet-5-5",
          EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
          RUNS: "1",
          ALLOW_TOOLS: "",
          TAGS: "",
          CASE: "",
          CASES: "",
          REAL_SERVERS: "false",
          SUITES: "plugins/multi-agent\tevals-selected\n",
          OUT: outDir,
        },
        encoding: "utf8",
      },
    );
    assert.equal(suiteProduced.status, 0, suiteProduced.stderr);

    const fromSuiteFile = buildEvalTelemetryRecord({
      MODE: "suite",
      LEG: "key",
      SUITES: "plugins/multi-agent\tevals-selected\n",
      OUT: outDir,
      OUTCOME: "success",
      EFFORT: "unset",
      RUN_ID: "49001",
      RUN_ATTEMPT: "1",
    });
    assert.equal(fromSuiteFile.effort, "high");
    const suiteSpan = buildEvalSpanRecord(fromSuiteFile);
    const suiteAttrs = Object.fromEntries(
      suiteSpan.resourceSpans[0].scopeSpans[0].spans[0].attributes.map((a) => [
        a.key,
        a.value.stringValue,
      ]),
    );
    assert.equal(suiteAttrs["gen_ai.request.effort"], "high");

    const passProduced = spawnSync(
      "bash",
      [fileURLToPath(new URL("./run-pass.sh", import.meta.url))],
      {
        env: {
          PATH: `${binDir}:${process.env.PATH}`,
          HOME: homeDir,
          RUNNER_TEMP: runnerTemp,
          CLAUDE_CODE_EFFORT_LEVEL: "medium",
          MAX_COST: "5",
          LANE_API_KEY: "sk-test",
          CLAUDE_CODE_OAUTH_TOKEN: "",
          EVAL_MODEL: "claude-sonnet-5-5",
          EVAL_JUDGE_MODEL: "claude-sonnet-5-5",
          DIR: "/tmp/plugin",
          TAGS: "",
          CASE: "",
          ABLATION: "none",
          OUT: passDir,
        },
        encoding: "utf8",
      },
    );
    assert.equal(passProduced.status, 0, passProduced.stderr);

    const fromPassFile = buildEvalTelemetryRecord({
      MODE: "pass",
      PASS: "a",
      LEG: "key",
      OUT: passDir,
      OUTCOME: "success",
      RUN_ID: "49002",
      RUN_ATTEMPT: "1",
    });
    assert.equal(fromPassFile.effort, "medium");

    const prepared = resolveTelemetryFields({
      env: { MODE: "suite", LEG: "key", JOB_STATUS: "success", RUNNER_TEMP: runnerTemp },
      options: resolveLegOptions({
        MODE: "suite",
        LEG: "key",
        EVENT_NAME: "workflow_dispatch",
        EFFORT: "xhigh",
      }),
      verdict: null,
    });
    const fromPrepared = buildEvalTelemetryRecord({
      MODE: "suite",
      LEG: "key",
      OUT: join(work, "absent"),
      SUITES: "plugins/demo\tevals\n",
      OUTCOME: "success",
      EFFORT: prepared.effort,
      RUN_ID: "49003",
      RUN_ATTEMPT: "1",
    });
    assert.equal(fromPrepared.effort, "xhigh");

    const envFirst = buildEvalTelemetryRecord({
      MODE: "suite",
      LEG: "key",
      OUT: outDir,
      SUITES: "plugins/multi-agent\tevals-selected\n",
      OUTCOME: "success",
      CLAUDE_CODE_EFFORT_LEVEL: "low",
      EFFORT: "xhigh",
      RUN_ID: "49004",
      RUN_ATTEMPT: "1",
    });
    assert.equal(envFirst.effort, "low");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});
