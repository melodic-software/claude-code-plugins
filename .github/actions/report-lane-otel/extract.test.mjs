// test-scope: .github/actions/report-lane-otel/action.yml .github/actions/report-lane-otel/extract.mjs .github/workflows/upstream-apply-changelog.yml .github/workflows/measure-skill-edit.yml plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { extractTelemetryMeta } from "./extract.mjs";

const SCRIPT = fileURLToPath(new URL("./extract.mjs", import.meta.url));
const ACTION = readFileSync(new URL("./action.yml", import.meta.url), "utf8");
const WORKFLOWS_DIR = new URL("../../workflows/", import.meta.url);
const REPO_ROOT = new URL("../../../", import.meta.url);
const CAPTURED_CLAUDE_RESULT = JSON.parse(
  readFileSync(new URL("plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json", REPO_ROOT), "utf8"),
);
const CAPTURED_JUDGE_RESULT = JSON.parse(
  readFileSync(new URL("plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json", REPO_ROOT), "utf8"),
);
const CAPTURED_EVAL_TRACE = fileURLToPath(
  new URL("plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl", REPO_ROOT),
);

test("extracts turns, models, usage, cost, duration, stop-reason, credential, and automation-otel artifact slug from captured Claude execution fixtures", () => {
  const work = mkdtempSync(join(tmpdir(), "report-lane-otel-"));
  try {
    const combinedResult = structuredClone(CAPTURED_CLAUDE_RESULT);
    combinedResult.modelUsage = {
      ...CAPTURED_CLAUDE_RESULT.modelUsage,
      ...CAPTURED_JUDGE_RESULT.modelUsage,
    };
    const execFile = join(work, "execution.json");
    writeFileSync(execFile, JSON.stringify([combinedResult]));

    const outFile = join(work, "github-output");
    writeFileSync(outFile, "");
    const run = spawnSync(process.execPath, [SCRIPT], {
      env: {
        PATH: process.env.PATH,
        GITHUB_OUTPUT: outFile,
        EXECUTION_FILE: execFile,
        LANE: "on-mutation-tests",
        LEG_ID: "generate-subscription",
        JOB_ID: "leg",
        RUN_ATTEMPT: "2",
        OUTCOME: "success",
        CREDENTIAL: "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN",
        FALLBACK_REASON: "credit-stop",
      },
      encoding: "utf8",
    });
    assert.equal(run.status, 0, run.stderr);
    const kv = Object.fromEntries(
      readFileSync(outFile, "utf8")
        .trim()
        .split("\n")
        .map((line) => {
          const idx = line.indexOf("=");
          return [line.slice(0, idx), line.slice(idx + 1)];
        }),
    );
    assert.deepEqual(kv, {
      "lane-id": "on-mutation-tests",
      "leg-id": "generate-subscription",
      "task-result": "success",
      "failure-class": "",
      "fallback-reason": "credit-stop",
      "stop-reason": "end_turn",
      credential: "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN",
      turns: "1",
      models: "claude-haiku-5-5,claude-opus-5-5",
      "duration-ms": "1855",
      "input-tokens": "2",
      "output-tokens": "4",
      "cache-read-tokens": "0",
      "cache-creation-tokens": "98015",
      "cost-usd": "0.019605200000000003",
      "artifact-name": "automation-otel-on-mutation-tests-generate-subscription-2",
      "file-stem": "on-mutation-tests-generate-subscription-2",
    });

    const jsonlMeta = extractTelemetryMeta({
      EXECUTION_FILE: CAPTURED_EVAL_TRACE,
      LANE: "on-scan-architecture",
      JOB_ID: "find-candidates",
      RUN_ATTEMPT: "1",
      OUTCOME: "success",
      CREDENTIAL: "AUTOMATIONS_CLAUDE_API_KEY",
    });
    assert.equal(jsonlMeta.turns, "3");
    assert.equal(jsonlMeta.models, "claude-opus-5-5");
    assert.equal(jsonlMeta["artifact-name"], "automation-otel-on-scan-architecture-find-candidates-1");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("drops secret-like credential values, prefers log-file usage, classifies failure classes, and falls back to record JSON", () => {
  const work = mkdtempSync(join(tmpdir(), "report-lane-otel-fail-"));
  try {
    const meta = extractTelemetryMeta({
      LANE: "upstream-apply-changelog scrub probe",
      LANE_ID: "upstream-apply-changelog-scrub-probe",
      JOB_ID: "verify-env-scrub-fallback",
      RUN_ATTEMPT: "1",
      OUTCOME: "failure",
      KNOWN_FAILURE_CLASS: "max-turns",
      CREDENTIAL: ["sk", "ant", "not", "a", "name"].join("-"),
      RECORD_JSON: JSON.stringify({
        turns: 6,
        durationMs: 4200,
        costUsd: 0.42,
        usage: { input: 10, output: 20, cacheRead: 30, cacheCreation: 40 },
        models: ["claude-sonnet-5-5"],
        credential: { secret: "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN" },
      }),
    });
    assert.equal(meta["lane-id"], "upstream-apply-changelog-scrub-probe");
    assert.equal(meta["leg-id"], "verify-env-scrub-fallback");
    assert.equal(meta["task-result"], "failure");
    assert.equal(meta["failure-class"], "max-turns");
    assert.equal(meta.credential, "FALLBACK_CLAUDE_CODE_OAUTH_TOKEN");
    assert.equal(meta.turns, "6");
    assert.equal(meta["duration-ms"], "4200");
    assert.equal(meta["input-tokens"], "10");
    assert.equal(meta["output-tokens"], "20");
    assert.equal(meta["cache-read-tokens"], "30");
    assert.equal(meta["cache-creation-tokens"], "40");
    assert.equal(meta["cost-usd"], "0.42");
    assert.equal(meta.models, "claude-sonnet-5-5");
    assert.equal(meta["artifact-name"], "automation-otel-upstream-apply-changelog-scrub-probe-verify-env-scrub-fallback-1");

    const execFile = join(work, "rate-limit.json");
    writeFileSync(execFile, JSON.stringify([{ type: "result", subtype: "error_during_execution", is_error: true, api_error_status: 429, num_turns: 2 }]));
    const logFile = join(work, "leg.jsonl");
    writeFileSync(logFile, `${JSON.stringify({ usage: { input_tokens: 99, output_tokens: 11, cache_read_input_tokens: 7, cache_creation_input_tokens: 5 } })}\n`);
    const rateLimited = extractTelemetryMeta({
      EXECUTION_FILE: execFile,
      LOG_FILE: logFile,
      LANE: "on-scan-architecture",
      OUTCOME: "failure",
    });
    assert.equal(rateLimited["failure-class"], "rate-limit");
    assert.equal(rateLimited["input-tokens"], "99");
    assert.equal(rateLimited["output-tokens"], "11");
    assert.equal(rateLimited["cache-read-tokens"], "7");
    assert.equal(rateLimited["cache-creation-tokens"], "5");

    const missing = extractTelemetryMeta({ EXECUTION_FILE: join(work, "absent.json"), LANE: "on-scan-architecture", OUTCOME: "failure" });
    assert.equal(missing["failure-class"], "no-execution");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("composite action publishes directly through publish-stage-telemetry with core-engine automation and 7-day retention", () => {
  assert.doesNotMatch(ACTION, /report-lane-[o]utcome/);
  assert.doesNotMatch(ACTION, /factory-[o]tel/);
  assert.match(ACTION, /uses: melodic-software\/ci-workflows\/\.github\/actions\/publish-stage-telemetry@main\n/);
  assert.match(ACTION, /if: always\(\) && !cancelled\(\) && steps\.meta\.outputs\.artifact-name != ''\n/);
  assert.match(ACTION, /core-engine: automation\n/);
  assert.match(ACTION, /capability: \$\{\{ steps\.meta\.outputs\.lane-id \}\}\n/);
  assert.match(ACTION, /retention-days: "7"/);
  assert.match(ACTION, /cache-creation-tokens: \$\{\{ steps\.meta\.outputs\.cache-creation-tokens \}\}/);
  assert.match(ACTION, /stop-reason: \$\{\{ steps\.meta\.outputs\.stop-reason \}\}/);
  assert.match(ACTION, /fallback-reason: \$\{\{ steps\.meta\.outputs\.fallback-reason \}\}/);
});

test("both surviving Claude maintenance workflows wire report-lane-otel on every leg under always() && !cancelled()", () => {
  const expected = [
    ["upstream-apply-changelog.yml", 6],
    ["measure-skill-edit.yml", 1],
  ];
  for (const [file, count] of expected) {
    const text = readFileSync(new URL(file, WORKFLOWS_DIR), "utf8");
    const usesMatches = text.match(/uses: \.\/\.(?:base|lane-trusted)\/\.github\/actions\/report-lane-otel\b/g) ?? [];
    assert.equal(usesMatches.length, count, `${file} report-lane-otel call count`);
    const blocks = text.split(/\n(?= {6}- name: )/).filter((b) => b.includes("/.github/actions/report-lane-otel"));
    assert.equal(blocks.length, count, `${file} report-lane-otel step blocks`);
    for (const block of blocks) {
      assert.match(block, /\n {8}if: always\(\) && !cancelled\(\) &&/, `${file} always() && !cancelled()`);
      assert.match(block, /# zizmor: ignore\[self-repository\]/, `${file} zizmor self-repository ignore`);
    }
  }
});
