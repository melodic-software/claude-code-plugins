// test-scope: .github/scripts/lib/claude-execution-log.mjs .github/scripts/lib/claude-execution-log.fixtures.mjs .github/scripts/plugin-eval/eval-handoff.mjs .github/scripts/plugin-eval/emit-eval-otel.mjs .github/actions/report-lane-otel/extract.mjs .github/scripts/lib/step-runtime.mjs plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { extractTelemetryMeta } from "../../actions/report-lane-otel/extract.mjs";
import { buildEvalTelemetryRecord } from "../plugin-eval/emit-eval-otel.mjs";
import { extractMessagesUsage as evalHandoffUsage } from "../plugin-eval/eval-handoff.mjs";
import { EXECUTION_LOG_FIXTURES, SPEND_LIMIT_MESSAGES } from "./claude-execution-log.fixtures.mjs";
import {
  classifyFailure,
  creditStopResetsAt,
  extractMessagesUsage,
  extractModels,
  extractStopReason,
  isCreditStop,
  mergeUsage,
  parseExecutionMessages,
  parseJsonLines,
  readUsageObject,
  sanitizeClosedToken,
  USAGE_KEYS,
} from "./claude-execution-log.mjs";
import { tempDir } from "./github-test-helpers.mjs";

test("parseJsonLines and parseExecutionMessages respect the explicit objectsOnly option", () => {
  const sample = '{"type":"result"}\n42\n"text"\nnull\nnot-json\n[1,2]\n';
  assert.deepEqual(parseJsonLines(sample), [{ type: "result" }, [1, 2]]);
  assert.deepEqual(parseJsonLines(sample, { objectsOnly: false }), [
    { type: "result" },
    42,
    "text",
    null,
    [1, 2],
  ]);
  assert.deepEqual(parseExecutionMessages('[{"type":"result"}, 42, null]'), [{ type: "result" }]);
  assert.deepEqual(
    parseExecutionMessages('[{"type":"result"}, 42, null]', { objectsOnly: false }),
    [{ type: "result" }, 42, null],
  );
  assert.deepEqual(parseExecutionMessages('{"type":"result"}'), [{ type: "result" }]);
  assert.deepEqual(parseExecutionMessages("   "), []);
});

test("sanitizeClosedToken validates closed tokens and extractStopReason prioritizes result, assistant, then non-success subtype", () => {
  assert.equal(sanitizeClosedToken("end_turn"), "end_turn");
  assert.equal(sanitizeClosedToken("  error_max_turns  "), "error_max_turns");
  assert.equal(sanitizeClosedToken("bad reason"), "");
  assert.equal(sanitizeClosedToken(null), "");
  assert.equal(
    extractStopReason([
      { type: "assistant", message: { stop_reason: "tool_use" } },
      { type: "result", stop_reason: "end_turn", subtype: "error_max_turns" },
    ]),
    "end_turn",
  );
  assert.equal(
    extractStopReason([
      { type: "assistant", message: { stop_reason: "tool_use" } },
      { type: "result", stop_reason: "bad value", subtype: "error_max_turns" },
    ]),
    "tool_use",
  );
  assert.equal(
    extractStopReason([{ type: "result", subtype: "error_max_turns" }]),
    "error_max_turns",
  );
  assert.equal(extractStopReason([{ type: "result", subtype: "success" }]), "");
  assert.equal(extractStopReason(null), "");
});

test("readUsageObject and mergeUsage honor the explicit round option across USAGE_KEYS aliases", () => {
  assert.equal(USAGE_KEYS.length, 4);
  const fractional = {
    input: null,
    input_tokens: 1.6,
    outputTokens: 2,
    cacheReadTokens: 3,
    cacheCreation: -1,
  };
  assert.deepEqual(readUsageObject(fractional), { output: 2, cacheRead: 3 });
  assert.deepEqual(readUsageObject(fractional, { round: true }), {
    input: 2,
    output: 2,
    cacheRead: 3,
  });
  const strictTarget = {};
  assert.equal(mergeUsage(strictTarget, fractional), true);
  assert.deepEqual(strictTarget, { output: 2, cacheRead: 3 });
  const roundedTarget = { input: 0, output: 0, cacheRead: 0, cacheCreation: 0 };
  assert.equal(mergeUsage(roundedTarget, fractional, { round: true }), true);
  assert.deepEqual(roundedTarget, { input: 2, output: 2, cacheRead: 3, cacheCreation: 0 });
  assert.equal(extractMessagesUsage("not-an-array"), null);
});

test("extractModels honors explicit order and sortModelUsage options", () => {
  const messages = [
    { type: "system", subtype: "init", model: " m-init " },
    { type: "result", modelUsage: { "m-z": {}, "m-a": {} } },
  ];
  assert.deepEqual(extractModels(messages), ["m-z", "m-a", "m-init"]);
  assert.deepEqual(extractModels(messages, { order: "init-first", sortModelUsage: true }), [
    "m-init",
    "m-a",
    "m-z",
  ]);
});

test("classifyFailure maps HTTP statuses, allowlisted error types, max-turns, and explicit detectCreditStop/exists/timedOut options", () => {
  for (const [status, expected] of [
    [401, "auth"],
    [402, "auth"],
    [403, "auth"],
    [429, "rate-limit"],
    [500, "overloaded"],
    [599, "overloaded"],
    [400, "other"],
  ]) {
    assert.equal(
      classifyFailure([{ type: "result", api_error_status: status }]),
      expected,
      String(status),
    );
  }
  for (const [errorType, expected] of [
    ["authentication_error", "auth"],
    ["billing_error", "auth"],
    ["permission_error", "auth"],
    ["rate_limit_error", "rate-limit"],
    ["overloaded_error", "overloaded"],
    ["timeout_error", "overloaded"],
    ["api_error", "overloaded"],
  ]) {
    assert.equal(
      classifyFailure([{ type: "result", errors: [`{"type":"${errorType}"}`] }]),
      expected,
      errorType,
    );
  }

  assert.equal(classifyFailure([], { exists: false }), "no-execution");
  assert.equal(classifyFailure([], { exists: false, timedOut: true }), "timeout");
  assert.equal(classifyFailure(SPEND_LIMIT_MESSAGES, { timedOut: true }), "timeout");
  assert.equal(
    classifyFailure(SPEND_LIMIT_MESSAGES, { detectCreditStop: true, exitCode: 1 }),
    "credit-stop",
  );
  assert.equal(
    classifyFailure(SPEND_LIMIT_MESSAGES, { detectCreditStop: false, exitCode: 1 }),
    "other",
  );
  assert.equal(
    classifyFailure(SPEND_LIMIT_MESSAGES, { detectCreditStop: true, exitCode: 0 }),
    "other",
  );
  assert.equal(isCreditStop(SPEND_LIMIT_MESSAGES, { exitCode: 1 }), true);
  assert.equal(creditStopResetsAt(SPEND_LIMIT_MESSAGES), "2026-11-01T00:00:00Z");
});

test("shared execution-log fixtures produce matching stop reason and usage across eval and lane entry points", () => {
  const work = tempDir("claude-exec-log-parity-");
  for (const fixture of EXECUTION_LOG_FIXTURES) {
    const traceFile = join(work, `${fixture.name}.jsonl`);
    writeFileSync(traceFile, fixture.jsonl);

    const resultsFile = join(work, `${fixture.name}-results.json`);
    writeFileSync(
      resultsFile,
      JSON.stringify({
        durationSeconds: 1,
        costUsd: 0.01,
        cases: [{ arms: { with: [{ tracePath: traceFile }] } }],
      }),
    );

    const evalRecord = buildEvalTelemetryRecord({
      MODE: "suite",
      LEG: "key",
      RESULTS: resultsFile,
      OUTCOME: "success",
      RUN_ID: "1",
      RUN_ATTEMPT: "1",
    });
    const laneMeta = extractTelemetryMeta({
      EXECUTION_FILE: traceFile,
      LANE: "parity-check",
      OUTCOME: "success",
    });
    const handoffUsage = evalHandoffUsage(parseExecutionMessages(fixture.jsonl));

    assert.equal(
      evalRecord.stopReason ?? "",
      fixture.expectedStopReason,
      `${fixture.name}: eval stopReason`,
    );
    assert.equal(
      laneMeta["stop-reason"],
      fixture.expectedStopReason,
      `${fixture.name}: lane stop-reason`,
    );
    assert.equal(
      laneMeta["stop-reason"],
      evalRecord.stopReason ?? "",
      `${fixture.name}: lane and eval stop-reason match`,
    );

    assert.deepEqual(evalRecord.usage, fixture.expectedUsage, `${fixture.name}: eval usage`);
    assert.deepEqual(handoffUsage, fixture.expectedUsage, `${fixture.name}: handoff usage`);
    assert.deepEqual(
      {
        input: Number(laneMeta["input-tokens"]),
        output: Number(laneMeta["output-tokens"]),
        cacheRead: Number(laneMeta["cache-read-tokens"]),
        cacheCreation: Number(laneMeta["cache-creation-tokens"]),
      },
      fixture.expectedUsage,
      `${fixture.name}: lane usage matches eval usage`,
    );
  }
});
