// test-scope: .github/actions/report-lane-otel/action.yml .github/actions/report-lane-otel/extract.mjs .github/workflows/upstream-apply-changelog.yml .github/workflows/post-merge-test-mutation-leg.yml .github/workflows/maintenance-tidy-code-upkeep.yml .github/workflows/maintenance-scan-architecture-find-leg.yml .github/workflows/maintenance-measure-skill-edit.yml plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl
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

test("extracts turns, models, stop-reason, credential name, and factory-otel artifact slug from captured Claude execution fixtures", () => {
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
        LANE: "post-merge-test-mutation",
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
      "lane-id": "post-merge-test-mutation",
      "leg-id": "generate-subscription",
      "task-result": "success",
      "failure-class": "",
      "fallback-reason": "credit-stop",
      "stop-reason": "end_turn",
      credential: "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN",
      turns: "1",
      models: "claude-haiku-5-5,claude-opus-5-5",
      "artifact-name": "factory-otel-post-merge-test-mutation-generate-subscription-2",
      "file-stem": "post-merge-test-mutation-generate-subscription-2",
    });

    const jsonlMeta = extractTelemetryMeta({
      EXECUTION_FILE: CAPTURED_EVAL_TRACE,
      LANE: "maintenance-scan-architecture",
      JOB_ID: "find-candidates",
      RUN_ATTEMPT: "1",
      OUTCOME: "success",
      CREDENTIAL: "AUTOMATIONS_CLAUDE_API_KEY",
    });
    assert.equal(jsonlMeta.turns, "3");
    assert.equal(jsonlMeta.models, "claude-opus-5-5");
    assert.equal(jsonlMeta["artifact-name"], "factory-otel-maintenance-scan-architecture-find-candidates-1");
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
});

test("drops secret-like credential values, falls back to record JSON, and maps failure/stop-reason", () => {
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
  assert.equal(meta.models, "claude-sonnet-5-5");
  assert.equal(meta["artifact-name"], "factory-otel-upstream-apply-changelog-scrub-probe-verify-env-scrub-fallback-1");
});

test("composite action runs publish-stage-telemetry under always() && !cancelled() with 7-day retention", () => {
  assert.match(ACTION, /uses: melodic-software\/ci-workflows\/\.github\/actions\/report-lane-outcome@main\n/);
  assert.match(ACTION, /uses: melodic-software\/ci-workflows\/\.github\/actions\/publish-stage-telemetry@main\n/);
  assert.match(ACTION, /if: always\(\) && !cancelled\(\) && steps\.meta\.outputs\.artifact-name != ''\n/);
  assert.match(ACTION, /retention-days: "7"/);
  assert.match(ACTION, /cache-creation-tokens: "\$\{\{ steps\.report\.outputs\.cache-creation-tokens \}\}"/);
  assert.match(ACTION, /stop-reason: "\$\{\{ steps\.meta\.outputs\.stop-reason \}\}"/);
  assert.match(ACTION, /fallback-reason: "\$\{\{ steps\.meta\.outputs\.fallback-reason \}\}"/);
});

test("all five Claude maintenance workflows wire report-lane-otel on every leg under always() && !cancelled()", () => {
  const expected = [
    ["upstream-apply-changelog.yml", 6],
    ["post-merge-test-mutation-leg.yml", 1],
    ["maintenance-tidy-code-upkeep.yml", 3],
    ["maintenance-scan-architecture-find-leg.yml", 1],
    ["maintenance-measure-skill-edit.yml", 1],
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
