// test-scope: .github/scripts/plugin-eval/eval-handoff.mjs .github/scripts/lib/claude-execution-log.mjs .github/scripts/plugin-eval/fixtures/captured-results.json plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { contractAtPin } from "../lib/ci-workflows-at-pin.mjs";
import { REPO_ROOT_URL, tempDir } from "../lib/github-test-helpers.mjs";
import { validRecord } from "../lib/lane-outcome.mjs";
import { selectPin } from "../lib/model-credential.mjs";
import {
  collectResultUsage,
  erroredTraces,
  extractMessagesUsage,
  isCreditStop,
  judgeLeg,
  judgeLegStreams,
  LOCAL_CLASSIFIER,
  linesToMessages,
  handoffReason as rawHandoffReason,
  toResultUsage,
  withPartials,
} from "./eval-handoff.mjs";

const handoffReason = (leg, ...rest) => rawHandoffReason({ leg }, ...rest);
const jsonl = (messages) => messages.map((m) => JSON.stringify(m)).join("\n");
const CAPTURED_RESULTS = JSON.parse(
  readFileSync(new URL("./fixtures/captured-results.json", import.meta.url), "utf8"),
);
const CAPTURED_CLAUDE_RESULT = JSON.parse(
  readFileSync(
    new URL(
      "plugins/session-flow/skills/running-retro/scripts/fixtures/claude-p-result.json",
      REPO_ROOT_URL,
    ),
    "utf8",
  ),
);
const CAPTURED_JUDGE_RESULT = JSON.parse(
  readFileSync(
    new URL(
      "plugins/source-control/scripts/fixtures/worktree-review-lane/judge-result-release.json",
      REPO_ROOT_URL,
    ),
    "utf8",
  ),
);
const CAPTURED_EVAL_TRACE = fileURLToPath(
  new URL(
    "plugins/evals/skills/plugin-eval/scripts/fixtures/run-validity/traces/IF6xuu.jsonl",
    REPO_ROOT_URL,
  ),
);

const SPEND_LIMIT_TEXT =
  "API Error: 400 You have reached your specified workspace API usage limits. You will regain access on 2026-11-01 at 00:00 UTC.";
const SPEND_LIMIT = [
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
];
const REJECTED_TEXT = "Invalid API key · Fix external API key";
const rejected = (status) => [
  {
    type: "assistant",
    error: "authentication_failed",
    is_api_error_message: true,
    api_error_status: status,
    message: {
      model: "<synthetic>",
      content: [{ type: "text", text: REJECTED_TEXT }],
      usage: { input_tokens: 0, output_tokens: 0 },
    },
  },
  {
    type: "result",
    subtype: "success",
    is_error: true,
    num_turns: 1,
    total_cost_usd: 0,
    api_error_status: status,
    terminal_reason: "api_error",
    result: REJECTED_TEXT,
    usage: { input_tokens: 0, output_tokens: 0 },
  },
];
const LIMITED = [
  { type: "system", subtype: "init" },
  {
    type: "rate_limit_event",
    rate_limit_info: { status: "rejected", resetsAt: 4102444800, rateLimitType: "five_hour" },
  },
  {
    type: "result",
    subtype: "success",
    is_error: true,
    num_turns: 1,
    api_error_status: 429,
    result: "limit",
    usage: { input_tokens: 0, output_tokens: 0 },
  },
];
const CLEAN = [
  { type: "system", subtype: "init" },
  { type: "result", subtype: "success", is_error: false, num_turns: 3 },
];

const CLI = new URL("./eval-handoff.mjs", import.meta.url).pathname;
const runCli = (env, options = {}) =>
  spawnSync(process.execPath, [CLI], { encoding: "utf8", env, ...options });

function legResult(dir) {
  const legFile = join(dir, "leg.json");
  const r = runCli({
    LEG: "key",
    RESULTS: join(dir, "results.json"),
    PROBE: join(dir, "probe.jsonl"),
    PROBE_EXIT: "0",
    LEG_RESULT: legFile,
  });
  assert.equal(r.status, 0, r.stderr);
  return readFileSync(legFile, "utf8");
}

test("a key leg hands off on a credit stop or a 401 or 402, never a 403 or a limit stop", () => {
  assert.equal(handoffReason("api-key", "credit-stop", 400), "credit-stop");
  assert.equal(handoffReason("api-key", "auth", 401), "auth");
  assert.equal(handoffReason("api-key", "auth", 402), "auth");
  assert.equal(handoffReason("api-key", "auth", 403), "", "a 403 stops the run");
  assert.equal(handoffReason("api-key", "auth", null), "", "auth with no status");
  assert.equal(handoffReason("api-key", "rate-limit", 429, { limitStop: true }), "");
  assert.equal(handoffReason("api-key", "", null), "");
});

test("a subscription leg hands off only when a fallback leg follows", () => {
  const ready = { fallbackReady: true };
  assert.equal(
    handoffReason("subscription", "rate-limit", null, { ...ready, limitStop: true }),
    "limit-stop",
  );
  assert.equal(
    handoffReason("subscription", "rate-limit", 429, { ...ready, limitStop: false }),
    "",
    "a 429 with no rejected window",
  );
  assert.equal(
    handoffReason("subscription", "other", 400, { ...ready, creditStop: true }),
    "credit-stop",
  );
  assert.equal(handoffReason("subscription", "auth", 401, ready), "auth");
  assert.equal(handoffReason("subscription", "auth", 403, ready), "");
  assert.equal(
    handoffReason("subscription", "rate-limit", null, { fallbackReady: false, limitStop: true }),
    "",
    "no fallback leg",
  );
  assert.equal(
    handoffReason("fallback", "rate-limit", null, { ...ready, limitStop: true }),
    "",
    "the fallback leg is the last",
  );
});

test("only runs that ended with an error are judged, their traces resolved against the result file", () => {
  const result = {
    cases: [
      {
        arms: {
          with: [
            { error: null, tracePath: "/k/ok.jsonl" },
            { error: "API error", tracePath: "run/2.jsonl" },
          ],
          without: [{ error: "timed out after 300s", tracePath: "/k/3.jsonl" }],
        },
      },
      { arms: { with: [{ error: "no trace kept" }] } },
    ],
  };
  assert.deepEqual(erroredTraces(result, "/out"), ["/out/run/2.jsonl", "/k/3.jsonl"]);
  assert.deepEqual(erroredTraces(null, "/out"), []);
});

test("the first stream that hands off decides, else the first stop class is kept", () => {
  const verdicts = {
    a: ["", ""],
    b: ["rate-limit", ""],
    c: ["auth", "auth"],
    d: ["credit-stop", "credit-stop"],
  };
  const classifier = {
    linesToMessages: (text) => [{ text }],
    judgeLeg: ({ executionFile }) => ({
      failureClass: verdicts[JSON.parse(readFileSync(executionFile, "utf8"))[0].text][0],
      resets: null,
      messages: [{}],
    }),
    isCreditStop: () => false,
    handoffReason: rawHandoffReason,
  };
  const key = { leg: "api-key", fallbackReady: false };
  const streams = (...names) => names.map((text) => ({ text, exitCode: 1 }));
  assert.deepEqual(judgeLegStreams(streams("a", "b"), key, classifier), {
    handoff: false,
    reason: "",
    laneClass: "rate-limit",
  });
  assert.deepEqual(judgeLegStreams(streams("a", "d", "b"), key, classifier), {
    handoff: true,
    reason: "credit-stop",
    laneClass: "credit-stop",
  });
  assert.deepEqual(judgeLegStreams(streams("a"), key, classifier), {
    handoff: false,
    reason: "",
    laneClass: "",
  });
  assert.deepEqual(judgeLegStreams([], key, classifier), {
    handoff: false,
    reason: "",
    laneClass: "",
  });
});

test("the local classifier runs without a ci-workflows checkout even under an invalid workspace package.json", () => {
  const ws = tempDir("eval-handoff-ws-");
  writeFileSync(join(ws, "package.json"), "not json {");
  writeFileSync(join(ws, "probe.jsonl"), jsonl(SPEND_LIMIT));
  const r = runCli(
    {
      PATH: process.env.PATH,
      LEG: "key",
      PROBE: join(ws, "probe.jsonl"),
      PROBE_EXIT: "1",
      RESULTS: "",
    },
    { cwd: ws },
  );
  assert.equal(r.status, 0, r.stderr);
  assert.equal(
    r.stdout,
    "handoff=true\nhandoff-reason=credit-stop\nlane-class=credit-stop\noutcome=failure\n",
  );
});

test("local judgeLeg returns the fields eval-handoff reads and detects credit stops", () => {
  const dir = tempDir("eval-handoff-shape-");
  const executionFile = join(dir, "execution.json");
  writeFileSync(executionFile, JSON.stringify(linesToMessages(jsonl(LIMITED))));
  const judged = judgeLeg({
    leg: { leg: "subscription" },
    executionFile,
    exitCode: 1,
    timedOut: false,
    maxTurns: "",
  });
  assert.equal(judged.failureClass, "rate-limit");
  assert.equal(judged.resets, "2100-01-01T00:00:00Z");
  assert.equal(judged.messages.at(-1).api_error_status, 429);
  assert.equal(isCreditStop(SPEND_LIMIT, { exitCode: 1 }), true);
  assert.equal(isCreditStop(SPEND_LIMIT, { exitCode: 0 }), false);
});

test("the local classifier: a key leg's observed spend-limit stop and 401 hand off, a 403 does not", () => {
  const key = { leg: "api-key", fallbackReady: false };
  assert.deepEqual(
    judgeLegStreams([{ text: jsonl(SPEND_LIMIT), exitCode: 1 }], key, LOCAL_CLASSIFIER),
    { handoff: true, reason: "credit-stop", laneClass: "credit-stop" },
  );
  assert.deepEqual(
    judgeLegStreams([{ text: jsonl(rejected(401)), exitCode: 1 }], key, LOCAL_CLASSIFIER),
    { handoff: true, reason: "auth", laneClass: "auth" },
  );
  assert.deepEqual(
    judgeLegStreams([{ text: jsonl(rejected(403)), exitCode: 1 }], key, LOCAL_CLASSIFIER),
    { handoff: false, reason: "", laneClass: "auth" },
  );
  assert.deepEqual(judgeLegStreams([{ text: jsonl(CLEAN), exitCode: 0 }], key, LOCAL_CLASSIFIER), {
    handoff: false,
    reason: "",
    laneClass: "",
  });
});

test("the local classifier: a subscription leg's limit stop and credit stop hand off to the fallback leg", () => {
  const sub = { leg: "subscription", fallbackReady: true };
  assert.deepEqual(
    judgeLegStreams([{ text: jsonl(LIMITED), exitCode: 1 }], sub, LOCAL_CLASSIFIER),
    { handoff: true, reason: "limit-stop", laneClass: "rate-limit" },
  );
  assert.equal(
    judgeLegStreams([{ text: jsonl(SPEND_LIMIT), exitCode: 1 }], sub, LOCAL_CLASSIFIER).reason,
    "credit-stop",
  );
  assert.equal(
    judgeLegStreams(
      [{ text: jsonl(LIMITED), exitCode: 1 }],
      { leg: "subscription", fallbackReady: false },
      LOCAL_CLASSIFIER,
    ).handoff,
    false,
  );
  assert.equal(
    judgeLegStreams(
      [{ text: jsonl(LIMITED), exitCode: 1 }],
      { leg: "fallback", fallbackReady: true },
      LOCAL_CLASSIFIER,
    ).handoff,
    false,
  );
});

const partial = (partialReason) => ({
  partial: true,
  partialReason,
  cases: [
    {
      arms: {
        with: [
          { error: "exit 1: Not logged in · Please run /login", tracePath: "/absent/trace.jsonl" },
        ],
      },
    },
  ],
});
const none = { handoff: false, reason: "", laneClass: "" };

test("a suite that ended auth_failed hands off as a refused credential, and never reads as success", () => {
  const results = [{ partial: false }, partial("auth_failed")];
  assert.deepEqual(
    withPartials(none, results, { leg: "api-key", fallbackReady: false }, LOCAL_CLASSIFIER),
    { handoff: true, reason: "auth", laneClass: "auth" },
  );
  assert.deepEqual(
    withPartials(none, results, { leg: "subscription", fallbackReady: true }, LOCAL_CLASSIFIER),
    { handoff: true, reason: "auth", laneClass: "auth" },
  );
  assert.deepEqual(
    withPartials(none, results, { leg: "subscription", fallbackReady: false }, LOCAL_CLASSIFIER),
    { handoff: false, reason: "", laneClass: "auth" },
    "no fallback leg",
  );
  assert.deepEqual(
    withPartials(none, results, { leg: "fallback", fallbackReady: true }, LOCAL_CLASSIFIER),
    { handoff: false, reason: "", laneClass: "auth" },
    "the fallback leg is the last",
  );
});

test("a suite stopped by its cost ceiling or an interrupt, or not partial, leaves the streams' verdict", () => {
  const key = { leg: "api-key", fallbackReady: false };
  for (const reason of ["cost_ceiling", "interrupted"])
    assert.deepEqual(withPartials(none, [partial(reason)], key, LOCAL_CLASSIFIER), none, reason);
  assert.deepEqual(
    withPartials(none, [{ partial: false, partialReason: null }, null], key, LOCAL_CLASSIFIER),
    none,
  );
  const limited = { handoff: false, reason: "", laneClass: "rate-limit" };
  assert.deepEqual(
    withPartials(limited, [partial("cost_ceiling")], key, LOCAL_CLASSIFIER),
    limited,
  );
  const credit = { handoff: true, reason: "credit-stop", laneClass: "credit-stop" };
  assert.deepEqual(
    withPartials(credit, [partial("auth_failed")], key, LOCAL_CLASSIFIER),
    credit,
    "a stream's handoff stands",
  );
});

test("the CLI hands a key leg off on an auth_failed suite whose runs kept no trace, and fails the fallback leg", () => {
  const dir = tempDir("eval-handoff-auth-");
  writeFileSync(
    join(dir, "results.json"),
    JSON.stringify({ durationSeconds: 1, costUsd: 0, ...partial("auth_failed") }),
  );
  writeFileSync(
    join(dir, "ceiling.json"),
    JSON.stringify({ durationSeconds: 1, costUsd: 5, ...partial("cost_ceiling") }),
  );
  const run = (leg, file) => runCli({ LEG: leg, FALLBACK_READY: "", RESULTS: join(dir, file) });
  assert.equal(
    run("key", "results.json").stdout,
    "handoff=true\nhandoff-reason=auth\nlane-class=auth\noutcome=failure\n",
  );
  assert.equal(
    run("fallback", "results.json").stdout,
    "handoff=false\nhandoff-reason=\nlane-class=auth\noutcome=failure\n",
  );
  assert.equal(
    run("key", "ceiling.json").stdout,
    "handoff=false\nhandoff-reason=\nlane-class=\noutcome=success\n",
  );
});

test("the CLI reads the probe and the errored runs, and writes the leg's duration for the lane record", () => {
  const dir = tempDir("eval-handoff-cli-");
  mkdirSync(join(dir, "t"));
  writeFileSync(join(dir, "probe.jsonl"), jsonl(CLEAN));
  writeFileSync(join(dir, "t/1.jsonl"), jsonl(LIMITED));
  writeFileSync(
    join(dir, "results.json"),
    JSON.stringify({
      durationSeconds: 7.5,
      costUsd: 0.25,
      cases: [{ arms: { with: [{ error: "API error", tracePath: "t/1.jsonl" }] } }],
    }),
  );
  writeFileSync(
    join(dir, "other.json"),
    JSON.stringify({
      durationSeconds: 2.5,
      costUsd: 0.5,
      cases: [{ arms: { with: [{ error: null, tracePath: "t/1.jsonl" }] } }],
    }),
  );
  const results = [
    join(dir, "other.json"),
    join(dir, "results.json"),
    join(dir, "absent.json"),
  ].join("\n");
  const run = (leg) =>
    runCli({
      LEG: leg,
      FALLBACK_READY: "true",
      RESULTS: results,
      PROBE: join(dir, "probe.jsonl"),
      PROBE_EXIT: "0",
      LEG_RESULT: join(dir, "leg.json"),
    });
  const sub = run("subscription");
  assert.equal(sub.status, 0, sub.stderr);
  assert.equal(
    sub.stdout,
    "handoff=true\nhandoff-reason=limit-stop\nlane-class=rate-limit\noutcome=failure\n",
  );
  assert.deepEqual(JSON.parse(readFileSync(join(dir, "leg.json"), "utf8")), [
    {
      type: "result",
      subtype: "error_during_execution",
      is_error: true,
      duration_ms: 10000,
      total_cost_usd: 0.75,
      usage: { input_tokens: 0, output_tokens: 0 },
    },
  ]);
  assert.equal(
    run("fallback").stdout,
    "handoff=false\nhandoff-reason=\nlane-class=rate-limit\noutcome=failure\n",
  );
  assert.equal(run("nope").status, 2);
});

test("extractMessagesUsage and collectResultUsage validate non-negative safe integers only and drop text fields", () => {
  assert.deepEqual(
    extractMessagesUsage([
      {
        type: "result",
        result: "PRIVATE_PROMPT_SECRET",
        usage: {
          input_tokens: 120,
          output_tokens: 45,
          cache_read_input_tokens: 300,
          cache_creation_input_tokens: 80,
          prompt: "LEAK_PROMPT",
          note: "LEAK_NOTE",
        },
      },
    ]),
    { input: 120, output: 45, cacheRead: 300, cacheCreation: 80 },
  );
  assert.deepEqual(
    extractMessagesUsage([
      {
        type: "result",
        usage: {
          input_tokens: 12.5,
          output_tokens: -1,
          cache_read_input_tokens: "300",
          cache_creation_input_tokens: null,
        },
      },
    ]),
    null,
    "floats, negative numbers, strings and nulls are rejected",
  );
  assert.deepEqual(
    extractMessagesUsage([
      {
        type: "assistant",
        message: {
          content: [{ type: "text", text: "ASSISTANT_TEXT_SECRET" }],
          usage: { input_tokens: 10, output_tokens: 5 },
        },
      },
      {
        type: "assistant",
        message: {
          content: [{ type: "text", text: "MORE_SECRET" }],
          usage: { input_tokens: 20, output_tokens: 7, cache_read_input_tokens: 9 },
        },
      },
    ]),
    { input: 30, output: 12, cacheRead: 9 },
  );
  assert.deepEqual(
    toResultUsage({ input: 10, output: 5, cacheRead: 1.5, cacheCreation: -3, extra: "SECRET" }),
    { input_tokens: 10, output_tokens: 5 },
  );
  assert.equal(collectResultUsage(null, "/tmp"), null);
});

test("LEG_RESULT aggregates count-only integer usage from captured eval results, traces, and probe without leaking text", () => {
  const dir = tempDir("eval-handoff-usage-");
  mkdirSync(join(dir, "t"));
  writeFileSync(join(dir, "probe.jsonl"), `${JSON.stringify(CAPTURED_CLAUDE_RESULT)}\n`);

  const multiModelResult = structuredClone(CAPTURED_CLAUDE_RESULT);
  multiModelResult.modelUsage = {
    ...CAPTURED_CLAUDE_RESULT.modelUsage,
    ...CAPTURED_JUDGE_RESULT.modelUsage,
  };
  writeFileSync(join(dir, "t/multi-model.jsonl"), `${JSON.stringify(multiModelResult)}\n`);
  copyFileSync(CAPTURED_EVAL_TRACE, join(dir, "t/IF6xuu.jsonl"));
  writeFileSync(join(dir, "t/judge-shape.jsonl"), `${JSON.stringify(CAPTURED_JUDGE_RESULT)}\n`);

  const captured = structuredClone(CAPTURED_RESULTS);
  captured.cases[0].arms.with = captured.cases[0].arms.with.slice(0, 2);
  captured.cases[0].arms.with[0].tracePath = "t/multi-model.jsonl";
  captured.cases[0].arms.with[1].tracePath = "t/IF6xuu.jsonl";
  captured.cases[0].arms.without = captured.cases[0].arms.without.slice(0, 1);
  captured.cases[0].arms.without[0].tracePath = "t/judge-shape.jsonl";
  writeFileSync(join(dir, "results.json"), JSON.stringify(captured));

  const raw = legResult(dir);
  assert.ok(!raw.includes("abandoned-stale"), "result rationale must not leak into LEG_RESULT");
  assert.ok(!raw.includes("worktree-include.sh"), "result evidence must not leak into LEG_RESULT");
  assert.ok(
    !raw.includes("playbooks:skill-authoring"),
    "trace tool input must not leak into LEG_RESULT",
  );
  assert.ok(
    !raw.includes("Permission to use Bash"),
    "trace tool result must not leak into LEG_RESULT",
  );

  const [msg] = JSON.parse(raw);
  assert.equal(msg.duration_ms, CAPTURED_RESULTS.durationSeconds * 1000);
  assert.equal(msg.total_cost_usd, CAPTURED_RESULTS.costUsd);
  assert.deepEqual(msg.usage, {
    input_tokens: 2 + 2 + 2 + 2 + 2,
    output_tokens: 4 + 4 + 676 + 17 + 676,
    cache_read_input_tokens: 0 + 0 + 4544 + 6696 + 4544,
    cache_creation_input_tokens: 98015 + 98015 + 2015 + 414 + 2015,
  });
  const laneRecord = validRecord({
    v: 1,
    lane: "plugin-eval",
    outcome: "success",
    credential: { secret: "EVALS_CLAUDE_API_KEY", kind: "api-key" },
    durationMs: msg.duration_ms,
    costUsd: msg.total_cost_usd,
    usage: {
      input: msg.usage.input_tokens,
      output: msg.usage.output_tokens,
      cacheRead: msg.usage.cache_read_input_tokens,
      cacheCreation: msg.usage.cache_creation_input_tokens,
    },
  });
  assert.notEqual(laneRecord, null, "count-only usage validates against the lane-outcome schema");
});

test("synthetic leak-filtering check strips prompt and arbitrary text from LEG_RESULT", () => {
  const dir = tempDir("eval-handoff-leak-");
  const secretA = "SECRET_PROMPT_ALPHA_98765";
  const secretB = "SECRET_EXTRA_USAGE_BETA_54321";
  writeFileSync(
    join(dir, "probe.jsonl"),
    jsonl([
      {
        type: "result",
        subtype: "success",
        is_error: false,
        result: secretA,
        usage: { input_tokens: 10, output_tokens: 2, extra: secretB },
      },
    ]),
  );
  writeFileSync(
    join(dir, "results.json"),
    JSON.stringify({ durationSeconds: 2, costUsd: 0.01, cases: [] }),
  );
  const raw = legResult(dir);
  assert.ok(!raw.includes(secretA), "probe result text must not leak into LEG_RESULT");
  assert.ok(!raw.includes(secretB), "extra usage text must not leak into LEG_RESULT");
  assert.deepEqual(JSON.parse(raw)[0].usage, { input_tokens: 10, output_tokens: 2 });
});

test("LEG_RESULT omits usage when no valid integer token counts exist", () => {
  const dir = tempDir("eval-handoff-nousage-");
  writeFileSync(join(dir, "probe.jsonl"), jsonl(CLEAN));
  writeFileSync(
    join(dir, "results.json"),
    JSON.stringify({ durationSeconds: 2, costUsd: 0.01, cases: [] }),
  );
  assert.deepEqual(JSON.parse(legResult(dir)), [
    {
      type: "result",
      subtype: "success",
      is_error: false,
      duration_ms: 2000,
      total_cost_usd: 0.01,
    },
  ]);
});

test("LOCAL_CLASSIFIER matches pinned ci-workflows run-automation-core handoff contract on SPEND_LIMIT, rejected(401/402/403), LIMITED, and CLEAN", async () => {
  const legWorkflow = readFileSync(
    new URL("../../workflows/pr-run-plugin-evals-leg.yml", import.meta.url),
    "utf8",
  );
  const upstream = await contractAtPin(selectPin(legWorkflow));
  const fixtures = [
    ["SPEND_LIMIT", SPEND_LIMIT, 1],
    ["rejected-401", rejected(401), 1],
    ["rejected-402", rejected(402), 1],
    ["rejected-403", rejected(403), 1],
    ["LIMITED", LIMITED, 1],
    ["CLEAN", CLEAN, 0],
  ];
  const legOptions = [
    { leg: "api-key", fallbackReady: false },
    { leg: "subscription", fallbackReady: true },
    { leg: "subscription", fallbackReady: false },
    { leg: "fallback", fallbackReady: true },
  ];
  for (const [name, messages, exitCode] of fixtures) {
    const stream = [{ text: jsonl(messages), exitCode }];
    for (const options of legOptions) {
      assert.deepEqual(
        judgeLegStreams(stream, options, LOCAL_CLASSIFIER),
        judgeLegStreams(stream, options, upstream),
        `${name} ${options.leg} fallbackReady=${options.fallbackReady}`,
      );
    }
  }
});
