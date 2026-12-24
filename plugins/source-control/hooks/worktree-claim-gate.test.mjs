import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const hook = join(here, "worktree-claim-gate.mjs");
const fixture = (name, file) =>
  readFileSync(join(here, "fixtures", "worktree-claim-gate", name, file), "utf8").trim();

const prompt = (text) => ({ type: "user", message: { role: "user", content: text } });
const bash = (command) => ({
  type: "assistant",
  message: {
    role: "assistant",
    content: [{ type: "tool_use", id: "t", name: "Bash", input: { command } }],
  },
});
const result = () => ({
  type: "user",
  message: { role: "user", content: [{ type: "tool_result", tool_use_id: "t", content: "ok" }] },
});
const say = (text) => ({
  type: "assistant",
  message: { role: "assistant", content: [{ type: "text", text }] },
});

function fire(message, entries, extra = {}, env = {}) {
  const dir = mkdtempSync(join(tmpdir(), "worktree-claim-gate-"));
  try {
    const transcript = join(dir, "session.jsonl");
    writeFileSync(transcript, entries.map((e) => JSON.stringify(e)).join("\n") + "\n");
    const payload = {
      session_id: "s",
      transcript_path: transcript,
      cwd: dir,
      hook_event_name: "Stop",
      stop_hook_active: false,
      last_assistant_message: message,
      ...extra,
    };
    const run = spawnSync(process.execPath, [hook], {
      input: JSON.stringify(payload),
      encoding: "utf8",
      env: { ...process.env, CLAUDE_PROJECT_DIR: dir, ...env },
    });
    assert.equal(run.status, 0, run.stderr);
    return run.stdout.trim() ? JSON.parse(run.stdout) : null;
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const turn = (commands) => [
  prompt("earlier"),
  say("ok"),
  prompt("check the worktrees"),
  ...commands.flatMap((c) => [bash(c), result()]),
];
const blocks = (out) => out?.decision === "block" && /worktree-audit/.test(out.reason);

test("with-mistake fixture: a whole-set claim after a partial loop blocks", () => {
  const commands = fixture("with-mistake", "commands.txt").split("\n");
  const out = fire(fixture("with-mistake", "message.txt"), turn(commands));
  assert.ok(blocks(out), JSON.stringify(out));
});

test("without-mistake fixture: the same claim after worktree-audit passes", () => {
  const commands = fixture("without-mistake", "commands.txt").split("\n");
  assert.equal(fire(fixture("without-mistake", "message.txt"), turn(commands)), null);
});

test("a quoted script path with a space, py -3 and a chained run count as the audit", () => {
  for (const command of [
    'python3 "/opt/plugin cache/source-control/scripts/worktree-audit.py"',
    "py -3 'D:/plugin cache/source-control/scripts/worktree-audit.py' --json",
    "cd /tmp && python worktree-audit.py",
    "/usr/bin/python3.12 /opt/source-control/scripts/worktree-audit.py",
    "D:\\Python312\\python.exe D:/source-control/scripts/worktree-audit.py",
  ]) {
    assert.equal(fire("All worktrees are merged and clean.", turn([command])), null, command);
  }
  assert.ok(
    blocks(
      fire(
        "All worktrees are clean.",
        turn(['python3 "/opt/plugin cache/worktree-audit.py" --root /tmp']),
      ),
    ),
  );
});

test("stop_hook_active=true never blocks", () => {
  const commands = fixture("with-mistake", "commands.txt").split("\n");
  const out = fire(fixture("with-mistake", "message.txt"), turn(commands), {
    stop_hook_active: true,
  });
  assert.equal(out, null);
});

test('"no worktrees changed" is not a claim', () => {
  assert.equal(fire("Done: no worktrees changed.", turn(["git status"])), null);
});

test("a report about one worktree is not a whole-set claim", () => {
  for (const message of [
    "No uncommitted changes remain in this worktree and the branch is pushed.",
    "No changes in this worktree are unpushed.",
  ]) {
    assert.equal(fire(message, turn(["git status"])), null, message);
  }
});

test('"all three worktrees I created are pushed" needs the audit', () => {
  assert.ok(blocks(fire("All three worktrees I created are pushed.", turn(["git push"]))));
});

test("a claim only inside a fenced code block is quoted, not made", () => {
  const message =
    "The old report said:\n```\nEvery worktree is clean with nothing unpushed.\n```\nI did not re-check it.";
  assert.equal(fire(message, turn(["git status"])), null);
});

test("an audit from an earlier turn does not cover this turn", () => {
  const entries = [
    prompt("first"),
    bash("python3 worktree-audit.py"),
    result(),
    prompt("second"),
    bash("git status"),
    result(),
  ];
  assert.ok(blocks(fire("Every worktree is clean.", entries)));
});

test("tool results inside the turn do not end it", () => {
  const entries = [
    prompt("go"),
    bash("python3 scripts/worktree-audit.py"),
    result(),
    bash("git log -1"),
    result(),
  ];
  assert.equal(fire("Every worktree is merged.", entries), null);
});

test("a turn longer than one read chunk is read back to its prompt", () => {
  const big = {
    ...result(),
    message: {
      role: "user",
      content: [{ type: "tool_result", tool_use_id: "t", content: "é".repeat(150000) }],
    },
  };
  const covered = [prompt("go"), bash("python3 worktree-audit.py"), big, bash("git log -1"), big];
  assert.equal(fire("Every worktree is merged.", covered), null);
  const stale = [
    prompt("first"),
    bash("python3 worktree-audit.py"),
    big,
    prompt("second"),
    bash("git status"),
    big,
  ];
  assert.ok(blocks(fire("Every worktree is merged.", stale)));
});

test("reading or grepping the script is not running it", () => {
  for (const command of [
    "cat plugins/source-control/scripts/worktree-audit.py",
    "grep -n worktree-audit README.md",
  ]) {
    assert.ok(blocks(fire("Every worktree is clean.", turn([command]))), command);
  }
});

test("a run narrowed with --root does not cover the whole set", () => {
  const command = "python3 scripts/worktree-audit.py --root /tmp/one-root";
  assert.ok(blocks(fire("Every worktree is clean.", turn([command]))));
});

test("a quantifier after the noun is still a whole-set claim", () => {
  assert.ok(blocks(fire("The worktrees are all clean and pushed.", turn(["git status"]))));
  assert.ok(blocks(fire("Worktrees: all merged.", turn(["git status"]))));
});

test('"none of" with unpushed or unmerged is a whole-set claim', () => {
  for (const message of [
    "None of the worktrees are unpushed.",
    "None of my worktrees is unmerged.",
  ]) {
    assert.ok(blocks(fire(message, turn(["git status"]))), message);
  }
});

test("a negation in an earlier clause does not cancel the claim", () => {
  for (const message of [
    "I didn't rerun the tests, but every worktree is clean and pushed.",
    "I did not touch main; all worktrees are clean.",
  ]) {
    assert.ok(blocks(fire(message, turn(["git status"]))), message);
  }
});

test("a negated whole-set sentence is not a claim", () => {
  assert.equal(
    fire("I did not audit all worktrees, so I can't say they are clean.", turn(["git status"])),
    null,
  );
});

test("a compaction summary does not end the turn", () => {
  const summary = { ...prompt("Summary of the conversation so far"), isCompactSummary: true };
  const entries = [
    prompt("go"),
    bash("python3 scripts/worktree-audit.py"),
    result(),
    summary,
    bash("git status"),
    result(),
  ];
  assert.equal(fire("Every worktree is merged.", entries), null);
});

test('a word that merely ends in "all" is not a quantifier', () => {
  assert.equal(fire("Reinstall worktrees as clean copies later.", turn(["git status"])), null);
});

test("an unreadable transcript never blocks", () => {
  const out = fire("Every worktree is clean.", [], {
    transcript_path: join(tmpdir(), "no-such-transcript.jsonl"),
  });
  assert.equal(out, null);
});

test("the on/off setting turns the hook off", () => {
  const commands = fixture("with-mistake", "commands.txt").split("\n");
  const out = fire(
    fixture("with-mistake", "message.txt"),
    turn(commands),
    {},
    {
      CLAUDE_PLUGIN_OPTION_WORKTREE_CLAIM_GATE_ENABLED: "false",
    },
  );
  assert.equal(out, null);
});
