// test-scope: .github/actions/report-lane-otel/action.yml .github/actions/report-lane-otel/extract.mjs .github/scripts/lib/claude-execution-log.mjs .github/scripts/lib/claude-execution-log.fixtures.mjs .github/workflows/upstream-apply-changelog.yml .github/workflows/on-claude-code-release.yml .github/workflows/_upstream-apply-changelog-leg.yml .github/workflows/_upstream-apply-changelog-scrub.yml plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { SPEND_LIMIT_MESSAGES } from "../../scripts/lib/claude-execution-log.fixtures.mjs";
import { repoUrl, tempDir } from "../../scripts/lib/github-test-helpers.mjs";
import { readOutputs } from "../check-kill-switch/fixtures/read-outputs.mjs";
import { extractTelemetryMeta } from "./extract.mjs";

const SCRIPT = fileURLToPath(new URL("./extract.mjs", import.meta.url));
const ACTION = readFileSync(new URL("./action.yml", import.meta.url), "utf8");
const WORKFLOWS_DIR = new URL("../../workflows/", import.meta.url);
const CAPTURED_CLAUDE_RESULT = JSON.parse(
  readFileSync(
    repoUrl("plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json"),
    "utf8",
  ),
);
const CAPTURED_JUDGE_RESULT = JSON.parse(
  readFileSync(
    repoUrl(
      "plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json",
    ),
    "utf8",
  ),
);
const CAPTURED_EVAL_TRACE = fileURLToPath(
  repoUrl("plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl"),
);

test("extracts turns, models, usage, cost, duration, stop-reason, credential, and automation-otel artifact slug from captured Claude execution fixtures", () => {
  const work = tempDir("report-lane-otel-");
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
  const kv = readOutputs(readFileSync(outFile, "utf8"));
  assert.deepEqual(kv, {
    "lane-id": "on-mutation-tests",
    "leg-id": "generate-subscription",
    "task-result": "success",
    "failure-class": "",
    handoff: "",
    "handoff-reason": "",
    "fallback-reason": "credit-stop",
    "stop-reason": "end_turn",
    credential: "AUTOMATIONS_CLAUDE_CODE_OAUTH_TOKEN",
    turns: "1",
    "max-turns": "",
    models: "claude-haiku-5-5,claude-opus-5-5",
    "duration-ms": "1855",
    "input-tokens": "4",
    "output-tokens": "680",
    "cache-read-tokens": "4544",
    "cache-creation-tokens": "100030",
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
  assert.equal(jsonlMeta["input-tokens"], "2");
  assert.equal(jsonlMeta["output-tokens"], "17");
  assert.equal(jsonlMeta["cache-read-tokens"], "6696");
  assert.equal(jsonlMeta["cache-creation-tokens"], "414");
  assert.equal(
    jsonlMeta["artifact-name"],
    "automation-otel-on-scan-architecture-find-candidates-1",
  );
});

test("lane telemetry leaves credit-stop classification to KNOWN_FAILURE_CLASS rather than inferring it from execution messages", () => {
  const work = tempDir("report-lane-otel-credit-stop-");
  const execFile = join(work, "spend-limit.json");
  writeFileSync(execFile, JSON.stringify(SPEND_LIMIT_MESSAGES));

  const inferred = extractTelemetryMeta({
    EXECUTION_FILE: execFile,
    LANE: "upstream-apply-changelog",
    OUTCOME: "failure",
  });
  assert.equal(inferred["failure-class"], "other");

  const explicit = extractTelemetryMeta({
    EXECUTION_FILE: execFile,
    LANE: "upstream-apply-changelog",
    OUTCOME: "failure",
    KNOWN_FAILURE_CLASS: "credit-stop",
  });
  assert.equal(explicit["failure-class"], "credit-stop");
});

test("drops secret-like credential values, prefers log-file usage, and classifies failure classes across status, max-turns, and error types", () => {
  const work = tempDir("report-lane-otel-fail-");
  const meta = extractTelemetryMeta({
    LANE: "on-claude-code-release scrub probe",
    LANE_ID: "on-claude-code-release-scrub-probe",
    JOB_ID: "verify-env-scrub-fallback",
    RUN_ATTEMPT: "1",
    OUTCOME: "failure",
    KNOWN_FAILURE_CLASS: "max-turns",
    CREDENTIAL: ["sk", "ant", "not", "a", "name"].join("-"),
    TURNS_INPUT: "6",
    MODELS_INPUT: "claude-sonnet-5-5",
  });
  assert.equal(meta["lane-id"], "on-claude-code-release-scrub-probe");
  assert.equal(meta["leg-id"], "verify-env-scrub-fallback");
  assert.equal(meta["task-result"], "failure");
  assert.equal(meta["failure-class"], "max-turns");
  assert.equal(meta.credential, "");
  assert.equal(meta.turns, "6");
  assert.equal(meta.models, "claude-sonnet-5-5");
  assert.equal(
    meta["artifact-name"],
    "automation-otel-on-claude-code-release-scrub-probe-verify-env-scrub-fallback-1",
  );

  const logFile = join(work, "leg.jsonl");
  writeFileSync(
    logFile,
    `${JSON.stringify({ usage: { input_tokens: 99, output_tokens: 11, cache_read_input_tokens: 7, cache_creation_input_tokens: 5 } })}\n`,
  );

  const capturedFailure = (overrides) => [
    {
      ...structuredClone(CAPTURED_CLAUDE_RESULT),
      is_error: true,
      subtype: "error_during_execution",
      api_error_status: null,
      ...overrides,
    },
  ];
  const apiErrorEnvelope = (errorType) =>
    `API Error: {"type":"error","error":{"type":"${errorType}","message":"synthetic failure derived from captured Claude result"}}`;

  const cases = [
    ["status-401", capturedFailure({ api_error_status: 401 }), "", "auth"],
    ["status-402", capturedFailure({ api_error_status: 402 }), "", "auth"],
    ["status-403", capturedFailure({ api_error_status: 403 }), "", "auth"],
    ["status-429", capturedFailure({ api_error_status: 429 }), "", "rate-limit"],
    ["status-500", capturedFailure({ api_error_status: 500 }), "", "overloaded"],
    ["status-503", capturedFailure({ api_error_status: 503 }), "", "overloaded"],
    ["status-400", capturedFailure({ api_error_status: 400 }), "", "other"],
    [
      "error-max-turns",
      capturedFailure({ subtype: "error_max_turns", num_turns: 12 }),
      "",
      "max-turns",
    ],
    [
      "success-over-max-turns",
      capturedFailure({ subtype: "success", num_turns: 11 }),
      "10",
      "max-turns",
    ],
    [
      "success-within-max-turns",
      capturedFailure({ subtype: "success", num_turns: 10 }),
      "10",
      "other",
    ],
    [
      "err-authentication",
      capturedFailure({ errors: [apiErrorEnvelope("authentication_error")] }),
      "",
      "auth",
    ],
    ["err-billing", capturedFailure({ errors: [apiErrorEnvelope("billing_error")] }), "", "auth"],
    [
      "err-permission",
      capturedFailure({ errors: [apiErrorEnvelope("permission_error")] }),
      "",
      "auth",
    ],
    [
      "err-rate-limit",
      capturedFailure({ errors: [apiErrorEnvelope("rate_limit_error")] }),
      "",
      "rate-limit",
    ],
    [
      "err-overloaded",
      capturedFailure({ errors: [apiErrorEnvelope("overloaded_error")] }),
      "",
      "overloaded",
    ],
    [
      "err-timeout",
      capturedFailure({ errors: [apiErrorEnvelope("timeout_error")] }),
      "",
      "overloaded",
    ],
    ["err-api", capturedFailure({ errors: [apiErrorEnvelope("api_error")] }), "", "overloaded"],
    ["empty-messages", [], "", "other"],
  ];
  for (const [name, payload, maxTurns, expectedClass] of cases) {
    const execFile = join(work, `${name}.json`);
    writeFileSync(execFile, JSON.stringify(payload));
    const classified = extractTelemetryMeta({
      EXECUTION_FILE: execFile,
      LOG_FILE: logFile,
      LANE: "on-scan-architecture",
      OUTCOME: "failure",
      MAX_TURNS: maxTurns,
    });
    assert.equal(classified["failure-class"], expectedClass, name);
    assert.equal(classified["input-tokens"], "99", `${name} input-tokens`);
    assert.equal(classified["output-tokens"], "11", `${name} output-tokens`);
    assert.equal(classified["cache-read-tokens"], "7", `${name} cache-read-tokens`);
    assert.equal(classified["cache-creation-tokens"], "5", `${name} cache-creation-tokens`);
  }

  const missing = extractTelemetryMeta({
    EXECUTION_FILE: join(work, "absent.json"),
    LANE: "on-scan-architecture",
    OUTCOME: "failure",
  });
  assert.equal(missing["failure-class"], "no-execution");
});

test("composite action publishes directly through publish-stage-telemetry with core-engine automation and 7-day retention", () => {
  assert.doesNotMatch(ACTION, /report-lane-[o]utcome/);
  assert.doesNotMatch(ACTION, /factory-[o]tel/);
  assert.match(
    ACTION,
    /uses: melodic-software\/ci-workflows\/\.github\/actions\/publish-stage-telemetry@main\n/,
  );
  assert.match(
    ACTION,
    /if: always\(\) && !cancelled\(\) && steps\.meta\.outputs\.artifact-name != ''\n/,
  );
  assert.match(ACTION, /"core-engine":"automation"/);
  assert.match(ACTION, /"capability":\{0\}/);
  assert.match(ACTION, /"retention-days":"7"/);
  assert.match(ACTION, /"cache-creation-tokens":\{16\}/);
  assert.match(ACTION, /"stop-reason":\{7\}/);
  assert.match(ACTION, /"fallback-reason":\{6\}/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.lane-id\)/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.cache-creation-tokens\)/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.stop-reason\)/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.fallback-reason\)/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.handoff\)/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.handoff-reason\)/);
  assert.match(ACTION, /toJSON\(steps\.meta\.outputs\.max-turns\)/);
});

test("extractTelemetryMeta reads optional fields from OPTIONS_JSON and rejects invalid JSON", () => {
  const meta = extractTelemetryMeta({
    LANE: "on-claude-code-release scrub probe",
    OUTCOME: "failure",
    JOB_ID: "fallback-job",
    RUN_ATTEMPT: "2",
    OPTIONS_JSON: JSON.stringify({
      "lane-id": "on-claude-code-release-scrub-probe",
      "leg-id": "verify-env-scrub",
      credential: "ISSUE_LANE_CLAUDE_API_KEY",
      handoff: true,
      "handoff-reason": "credit-stop",
      "known-failure-class": "credit-stop",
      "max-turns": 6,
      turns: 4,
      models: "claude-sonnet-5-5",
      "fallback-reason": "no-key",
    }),
  });
  assert.equal(meta["lane-id"], "on-claude-code-release-scrub-probe");
  assert.equal(meta["leg-id"], "verify-env-scrub");
  assert.equal(meta.credential, "ISSUE_LANE_CLAUDE_API_KEY");
  assert.equal(meta.handoff, "true");
  assert.equal(meta["handoff-reason"], "credit-stop");
  assert.equal(meta["failure-class"], "credit-stop");
  assert.equal(meta["max-turns"], "6");
  assert.equal(meta.turns, "4");
  assert.equal(meta.models, "claude-sonnet-5-5");
  assert.equal(meta["fallback-reason"], "no-key");
  assert.throws(
    () => extractTelemetryMeta({ LANE: "x", OUTCOME: "success", OPTIONS_JSON: "[]" }),
    /JSON object/,
  );
  assert.throws(() =>
    extractTelemetryMeta({ LANE: "x", OUTCOME: "success", OPTIONS_JSON: "not-json" }),
  );
});

test("models are trimmed, deduplicated and capped at eight, from the explicit list or else the messages", () => {
  const work = tempDir("report-lane-otel-models-");
  const file = join(work, "execution.json");
  const inits = [" m1 ", "m1", "bad name", 7, "m2", "m3", "m4", "m5", "m6", "m7", "m8"].map(
    (model) => ({ type: "system", subtype: "init", model }),
  );
  writeFileSync(
    file,
    JSON.stringify([
      ...inits,
      { type: "result", subtype: "success", modelUsage: { m0: {}, m2: {} } },
    ]),
  );
  const models = (input) =>
    extractTelemetryMeta({
      LANE: "x",
      OUTCOME: "success",
      EXECUTION_FILE: file,
      MODELS_INPUT: input,
    }).models;
  assert.equal(models(undefined), "m0,m2,m1,m3,m4,m5,m6,m7");
  assert.equal(models(" , bad name"), "m0,m2,m1,m3,m4,m5,m6,m7");
  assert.equal(models("a, b,a,bad name,c,d,e,f,g,h,i"), "a,b,c,d,e,f,g,h");
});

test("both apply-changelog workflows wire report-lane-otel on every leg under always() && !cancelled()", () => {
  const expected = [
    ["_upstream-apply-changelog-leg.yml", 1],
    ["_upstream-apply-changelog-scrub.yml", 1],
  ];
  for (const [file, count] of expected) {
    const text = readFileSync(new URL(file, WORKFLOWS_DIR), "utf8");
    const usesMatches =
      text.match(/uses: (?:\$\/|\.\/\.lane-trusted\/)\.github\/actions\/report-lane-otel\b/g) ?? [];
    assert.equal(usesMatches.length, count, `${file} report-lane-otel call count`);
    const blocks = text
      .split(/\n(?= {6}- name: )/)
      .filter((b) => b.includes("/.github/actions/report-lane-otel"));
    assert.equal(blocks.length, count, `${file} report-lane-otel step blocks`);
    for (const block of blocks) {
      assert.match(
        block,
        /\n {8}if: always\(\) && !cancelled\(\) &&/,
        `${file} always() && !cancelled()`,
      );
      if (block.includes("uses: ./.lane-trusted/")) {
        assert.match(
          block,
          /# zizmor: ignore\[self-repository\]/,
          `${file} zizmor self-repository ignore`,
        );
      } else {
        assert.doesNotMatch(
          block,
          /# zizmor: ignore\[self-repository\]/,
          `${file} no self-repository ignore on $/`,
        );
      }
    }
  }
  const caller = readFileSync(new URL("upstream-apply-changelog.yml", WORKFLOWS_DIR), "utf8");
  assert.equal(
    (caller.match(/uses: \$\/\.github\/workflows\/_upstream-apply-changelog-leg\.yml\b/g) ?? [])
      .length,
    3,
  );
  const releaseCaller = readFileSync(new URL("on-claude-code-release.yml", WORKFLOWS_DIR), "utf8");
  assert.equal(
    (
      releaseCaller.match(
        /uses: \$\/\.github\/workflows\/_upstream-apply-changelog-scrub\.yml\b/g,
      ) ?? []
    ).length,
    3,
  );
});
