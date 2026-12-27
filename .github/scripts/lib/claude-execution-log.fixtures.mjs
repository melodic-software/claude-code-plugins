import { readFileSync } from "node:fs";

import { repoUrl } from "./github-test-helpers.mjs";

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
const CAPTURED_EVAL_TRACE_TEXT = readFileSync(
  repoUrl("plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl"),
  "utf8",
);

const jsonl = (messages) => `${messages.map((msg) => JSON.stringify(msg)).join("\n")}\n`;

const combinedResult = structuredClone(CAPTURED_CLAUDE_RESULT);
combinedResult.modelUsage = {
  ...CAPTURED_CLAUDE_RESULT.modelUsage,
  ...CAPTURED_JUDGE_RESULT.modelUsage,
};

const emptyModelUsageResult = structuredClone(CAPTURED_JUDGE_RESULT);
emptyModelUsageResult.modelUsage = Object.fromEntries(
  Object.keys(CAPTURED_JUDGE_RESULT.modelUsage).map((name) => [name, {}]),
);

export const SPEND_LIMIT_TEXT =
  "API Error: 400 You have reached your specified workspace API usage limits. You will regain access on 2026-11-01 at 00:00 UTC.";

export const SPEND_LIMIT_MESSAGES = Object.freeze([
  {
    type: "assistant",
    error: "unknown",
    is_api_error_message: true,
    api_error_status: 400,
    message: {
      model: "<synthetic>",
      content: [{ type: "text", text: SPEND_LIMIT_TEXT }],
      usage: { input_tokens: 0, output_tokens: 0 },
    },
  },
  {
    type: "result",
    subtype: "success",
    is_error: true,
    num_turns: 1,
    total_cost_usd: 0,
    api_error_status: 400,
    terminal_reason: "api_error",
    result: SPEND_LIMIT_TEXT,
    usage: { input_tokens: 0, output_tokens: 0 },
  },
]);

export const EXECUTION_LOG_FIXTURES = Object.freeze([
  {
    name: "single-model-result",
    jsonl: jsonl([CAPTURED_CLAUDE_RESULT]),
    expectedStopReason: "end_turn",
    expectedUsage: { input: 2, output: 4, cacheRead: 0, cacheCreation: 98015 },
  },
  {
    name: "multi-model-usage",
    jsonl: jsonl([combinedResult]),
    expectedStopReason: "end_turn",
    expectedUsage: { input: 4, output: 680, cacheRead: 4544, cacheCreation: 100030 },
  },
  {
    name: "empty-model-usage-falls-back-to-result-usage",
    jsonl: jsonl([emptyModelUsageResult]),
    expectedStopReason: "tool_use",
    expectedUsage: { input: 2, output: 676, cacheRead: 4544, cacheCreation: 2015 },
  },
  {
    name: "assistant-usage-only-captured-trace",
    jsonl: CAPTURED_EVAL_TRACE_TEXT,
    expectedStopReason: "",
    expectedUsage: { input: 2, output: 17, cacheRead: 6696, cacheCreation: 414 },
  },
  {
    name: "assistant-stop-reason-and-summed-usage",
    jsonl: jsonl([
      { type: "system", subtype: "init", model: "claude-sonnet" },
      {
        type: "assistant",
        message: {
          stop_reason: "tool_use",
          usage: {
            input_tokens: 10,
            output_tokens: 5,
            cache_read_input_tokens: 2,
            cache_creation_input_tokens: 1,
          },
        },
      },
      {
        type: "assistant",
        message: {
          stop_reason: "max_tokens",
          usage: {
            input_tokens: 20,
            output_tokens: 7,
            cache_read_input_tokens: 9,
            cache_creation_input_tokens: 3,
          },
        },
      },
      { type: "result", subtype: "success", is_error: false, num_turns: 2 },
    ]),
    expectedStopReason: "max_tokens",
    expectedUsage: { input: 30, output: 12, cacheRead: 11, cacheCreation: 4 },
  },
  {
    name: "non-success-subtype-stop-reason",
    jsonl: jsonl([
      {
        type: "result",
        subtype: "error_max_turns",
        is_error: true,
        num_turns: 12,
        usage: {
          input_tokens: 15,
          output_tokens: 8,
          cache_read_input_tokens: 0,
          cache_creation_input_tokens: 0,
        },
      },
    ]),
    expectedStopReason: "error_max_turns",
    expectedUsage: { input: 15, output: 8, cacheRead: 0, cacheCreation: 0 },
  },
]);
