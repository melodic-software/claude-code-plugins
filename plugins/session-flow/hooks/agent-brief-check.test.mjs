import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { withPrompt as agentCall, asTool, capturedEvent } from "./fixtures/derive.mjs";

const CAPTURED = capturedEvent();
const here = dirname(fileURLToPath(import.meta.url));
const hook = join(here, "agent-brief-check.mjs");
const envelopeSchema = join(
  here,
  "..",
  "..",
  "..",
  "docs",
  "contracts",
  "hook-telemetry",
  "envelope.schema.json",
);

const PART_NAMES = {
  why: /goal and why/,
  done: /done-when check/,
  stop: /when to stop and ask/,
  context: /context it cannot find by reading the repo/,
  return: /shape of its return/,
};

const PIECES = {
  task: "Audit plugins/session-flow/hooks for unbounded stdin reads.",
  why: "This matters because a hook that waits on stdin can hang every tool call in a session.",
  context:
    "We already ruled out the observer hooks, and the owner decided a 2 s idle bound is the standard.",
  done: "Done when every .mjs hook in that folder is classified bounded or unbounded with a file:line citation.",
  stop: "If a file does not parse or you are unsure what counts as a read, stop and ask instead of guessing.",
  return: "Return a markdown table with one row per file, under 200 words.",
};
const COMPLETE = Object.values(PIECES).join(" ");
const briefWithout = (id) =>
  Object.entries(PIECES)
    .filter(([key]) => key !== id)
    .map(([, text]) => text)
    .join(" ");

const ONE_LINE = CAPTURED.tool_input.prompt;

function cleanEnv(extra = {}) {
  const env = {};
  for (const [key, value] of Object.entries(process.env)) {
    if (
      key.startsWith("CLAUDE_PLUGIN_OPTION_") ||
      key === "CLAUDE_PROJECT_DIR" ||
      key === "HOOK_TELEMETRY_SINK"
    )
      continue;
    env[key] = value;
  }
  return { ...env, CLAUDE_PLUGIN_OPTION_AGENT_BRIEF_CHECK_ENABLED: "true", ...extra };
}

function run(input, env = {}) {
  const res = spawnSync(process.execPath, [hook], {
    input: typeof input === "string" ? input : JSON.stringify(input),
    env: cleanEnv(env),
    encoding: "utf8",
    timeout: 10000,
  });
  return { status: res.status, stdout: res.stdout, stderr: res.stderr };
}

function contextOf(stdout) {
  const out = JSON.parse(stdout);
  assert.equal(out.hookSpecificOutput.hookEventName, "PreToolUse");
  return out.hookSpecificOutput.additionalContext;
}

function withSink(fn) {
  const dir = mkdtempSync(join(tmpdir(), "agent-brief-check-"));
  const out = join(dir, "events.jsonl");
  const sink = join(dir, "sink.sh");
  writeFileSync(sink, `#!/bin/sh\ncat >> '${out}'\n`);
  chmodSync(sink, 0o755);
  try {
    return fn({ dir, out, env: { HOOK_TELEMETRY_SINK: sink, CLAUDE_PROJECT_DIR: dir } });
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

function readEvents(file, count) {
  const deadline = Date.now() + 5000;
  let lines = [];
  while (Date.now() < deadline) {
    lines = existsSync(file) ? readFileSync(file, "utf8").split("\n").filter(Boolean) : [];
    if (lines.length >= count) break;
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 50);
  }
  return lines.map((line) => JSON.parse(line));
}

test("a complete brief adds no context", () => {
  const res = run(agentCall(COMPLETE));
  assert.equal(res.status, 0);
  assert.equal(res.stdout, "");
});

test("a fork is never checked", () => {
  const call = agentCall(ONE_LINE);
  assert.equal(
    run({ ...call, tool_input: { ...call.tool_input, subagent_type: "fork" } }).stdout,
    "",
  );
});

test("a one-line brief names every part as missing", () => {
  const res = run(agentCall(ONE_LINE));
  assert.equal(res.status, 0);
  const context = contextOf(res.stdout);
  for (const [id, name] of Object.entries(PART_NAMES))
    assert.match(context, name, `names ${id}, a part issue #21336 lists`);
  assert.match(
    context,
    /\/session-flow:orchestrate imperative 2/,
    "points at imperative 2 instead of copying it",
  );
});

for (const id of Object.keys(PART_NAMES)) {
  test(`a brief missing only ${id} names that part and no other`, () => {
    const context = contextOf(run(agentCall(briefWithout(id))).stdout);
    for (const [other, name] of Object.entries(PART_NAMES)) {
      if (other === id) assert.match(context, name, `names ${other}`);
      else assert.doesNotMatch(context, name, `does not name ${other}`);
    }
  });
}

test("a non-Agent tool call emits nothing, on stdout or to the telemetry sink", () => {
  withSink(({ env, out }) => {
    for (const tool of ["Bash", "Workflow"]) {
      const res = run(asTool(tool), env);
      assert.equal(res.status, 0);
      assert.equal(res.stdout, "", tool);
    }
    assert.equal(run(agentCall(COMPLETE), env).stdout, "");
    const events = readEvents(out, 1);
    assert.equal(events.length, 1, "only the Agent control call reached the sink");
    assert.equal(events[0].data.verdict, "complete");
  });
});

test("the hook never returns a deny decision and never exits 2", () => {
  const inputs = [
    agentCall(ONE_LINE),
    agentCall(COMPLETE),
    agentCall(""),
    agentCall(undefined),
    agentCall(42),
    "not json",
    "",
  ];
  for (const input of inputs) {
    const res = run(input);
    assert.equal(res.status, 0, `exit status for ${JSON.stringify(input)}`);
    if (res.stdout === "") continue;
    const out = JSON.parse(res.stdout);
    assert.equal(out.decision, undefined);
    assert.equal(out.hookSpecificOutput.permissionDecision, undefined);
    assert.deepEqual(Object.keys(out.hookSpecificOutput).sort(), [
      "additionalContext",
      "hookEventName",
    ]);
  }
});

test("the hook is off by default and emits nothing", () => {
  withSink(({ env, out }) => {
    const off = run(agentCall(ONE_LINE), {
      ...env,
      CLAUDE_PLUGIN_OPTION_AGENT_BRIEF_CHECK_ENABLED: undefined,
    });
    assert.equal(off.status, 0);
    assert.equal(off.stdout, "");
    assert.notEqual(
      run(agentCall(ONE_LINE), env).stdout,
      "",
      "control: the same call with the option on adds context",
    );
    assert.equal(readEvents(out, 1).length, 1, "only the control call reached the sink");
  });
});

test("a repository file set to true turns the hook on unless the user set false", () => {
  withSink(({ dir }) => {
    mkdirSync(join(dir, "docs", "conventions"), { recursive: true });
    writeFileSync(
      join(dir, "docs", "conventions", "session-flow.yaml"),
      "agent_brief_check_enabled: true\n",
    );
    const env = {
      CLAUDE_PROJECT_DIR: dir,
      HOME: join(tmpdir(), "agent-brief-check-no-home"),
      CLAUDE_PLUGIN_OPTION_AGENT_BRIEF_CHECK_ENABLED: undefined,
    };
    assert.notEqual(run(agentCall(ONE_LINE), env).stdout, "");
    const userOff = run(agentCall(ONE_LINE), {
      ...env,
      CLAUDE_PLUGIN_OPTION_AGENT_BRIEF_CHECK_ENABLED: "false",
    });
    assert.equal(userOff.stdout, "");
  });
});

test("each verdict sends one telemetry envelope naming the missing parts", () => {
  withSink(({ env, out }) => {
    run(agentCall(ONE_LINE), env);
    run(agentCall(briefWithout("return")), env);
    const events = readEvents(out, 2);
    assert.equal(events.length, 2);
    const required = JSON.parse(readFileSync(envelopeSchema, "utf8")).required;
    for (const event of events) {
      for (const key of required) assert.ok(key in event, `envelope has ${key}`);
      assert.equal(event.hook, "agent-brief-check");
      assert.equal(event.hook_event, "PreToolUse");
      assert.equal(event.status, "ok");
      assert.equal(event.session_id, CAPTURED.session_id);
      assert.equal(event.prompt_id, CAPTURED.prompt_id);
      assert.equal(event.tool_use_id, CAPTURED.tool_use_id);
      assert.equal(event.data.subagent_type, CAPTURED.tool_input.subagent_type);
      assert.equal(
        JSON.stringify(event).includes("API endpoints"),
        false,
        "the prompt text never reaches the sink",
      );
    }
    const byChars = Object.fromEntries(
      events.map((event) => [event.data.prompt_chars, event.data]),
    );
    assert.deepEqual(byChars[ONE_LINE.length], {
      verdict: "incomplete",
      missing: ["why", "done", "stop", "context", "return"],
      prompt_chars: ONE_LINE.length,
      subagent_type: CAPTURED.tool_input.subagent_type,
    });
    assert.deepEqual(byChars[briefWithout("return").length].missing, ["return"]);
  });
});

const ISSUE_ENVELOPE = [
  "Topic: does library A support streaming uploads",
  "Reason: picks the upload library for the owner",
  "Memory slice: .work/research/a-streaming/",
  "Memory root: .work/research",
  "Budget: medium",
  "Turn budget: 20",
  "Capability flags: nested spawning unavailable",
  "Source breadth: high",
  "Evidence use: internal",
  "Research config: corroborators=2 recency=6/18/36",
  "Return: your return block, under 4,096 bytes with persistence: written",
].join("\n");

function spawnAs(subagentType, prompt) {
  const event = agentCall(prompt);
  event.tool_input.subagent_type = subagentType;
  return event;
}

const ENVELOPE_GAPS = { done: PART_NAMES.done, stop: PART_NAMES.stop, context: PART_NAMES.context };

function assertNamesEnvelopeGaps(context) {
  for (const [id, name] of Object.entries(ENVELOPE_GAPS))
    assert.match(context, name, `names ${id}`);
  assert.doesNotMatch(context, PART_NAMES.why, "Reason: satisfies why");
  assert.doesNotMatch(context, PART_NAMES.return, "Return: satisfies return");
}

test("a labeled envelope sent to a plugin agent adds no context", () => {
  const res = run(spawnAs("discovery:researcher", ISSUE_ENVELOPE));
  assert.equal(res.status, 0);
  assert.equal(res.stdout, "");
});

test("decide gives a labeled envelope sent to a plugin agent no context", async () => {
  const { decide } = await import(hook);
  assert.equal(decide(spawnAs("discovery:researcher", ISSUE_ENVELOPE)).context, null);
});

test("an indented labeled envelope sent to a plugin agent adds no context", () => {
  const indented = ISSUE_ENVELOPE.split("\n")
    .map((line, i) => (i === 0 ? line : `           ${line}`))
    .join("\n");
  assert.equal(run(spawnAs("discovery:researcher", `\n${indented}\n\n`)).stdout, "");
});

for (const builtIn of ["general-purpose", "Explore", "Plan", "claude"]) {
  test(`the same envelope sent to built-in ${builtIn} still names its gaps`, () => {
    assertNamesEnvelopeGaps(contextOf(run(spawnAs(builtIn, ISSUE_ENVELOPE)).stdout));
  });
}

test("a prose prompt sent to a plugin agent still names its gaps", () => {
  const prose =
    "Research whether library A supports streaming uploads.\nLook at its docs and changelog.\nCompare it with library B.\nWrite up what you find.";
  const context = contextOf(run(spawnAs("discovery:researcher", prose)).stdout);
  for (const name of Object.values(ENVELOPE_GAPS)) assert.match(context, name);
});

test("an envelope with one prose line sent to a plugin agent still names its gaps", () => {
  const mixed = `${ISSUE_ENVELOPE}\nplease be thorough and look everywhere you can think of`;
  assertNamesEnvelopeGaps(contextOf(run(spawnAs("discovery:researcher", mixed)).stdout));
});

const PUBLISH_VERIFIER_ENVELOPE = [
  "Target: .work/research/a-streaming/index.md",
  "Rows: 4, 7, 12, 14",
  "Corroborators: 2",
].join("\n");

test("a three-line labeled envelope sent to a plugin agent adds no context", () => {
  assert.equal(run(spawnAs("discovery:research-verifier", PUBLISH_VERIFIER_ENVELOPE)).stdout, "");
});

for (const [name, eol] of [
  ["CRLF", "\r\n"],
  ["bare CR", "\r"],
]) {
  test(`a labeled envelope with ${name} line endings sent to a plugin agent adds no context`, () => {
    assert.equal(
      run(spawnAs("discovery:researcher", ISSUE_ENVELOPE.split("\n").join(eol))).stdout,
      "",
    );
  });
}

test("fewer than three labeled lines sent to a plugin agent still names its gaps", () => {
  const short = ISSUE_ENVELOPE.split("\n").slice(0, 2).join("\n");
  const context = contextOf(run(spawnAs("discovery:researcher", short)).stdout);
  for (const name of Object.values(ENVELOPE_GAPS)) assert.match(context, name);
});

test("a skipped envelope keeps its cue verdict in telemetry and records the skip", () => {
  withSink(({ env, out }) => {
    run(spawnAs("discovery:researcher", ISSUE_ENVELOPE), env);
    run(spawnAs("general-purpose", ISSUE_ENVELOPE), env);
    const events = readEvents(out, 2);
    assert.equal(events.length, 2);
    const byType = Object.fromEntries(
      events.map((event) => [event.data.subagent_type, event.data]),
    );
    const expectedMissing = ["done", "stop", "context"];
    assert.deepEqual(byType["discovery:researcher"], {
      verdict: "incomplete",
      missing: expectedMissing,
      prompt_chars: ISSUE_ENVELOPE.length,
      subagent_type: "discovery:researcher",
      skipped: "labeled-envelope",
    });
    assert.deepEqual(byType["general-purpose"], {
      verdict: "incomplete",
      missing: expectedMissing,
      prompt_chars: ISSUE_ENVELOPE.length,
      subagent_type: "general-purpose",
    });
  });
});
