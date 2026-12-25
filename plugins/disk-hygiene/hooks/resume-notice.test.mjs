// test-scope: plugins/disk-hygiene/hooks/hooks.json

import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { decide, markerCandidates, NOTICE, SUBDIR } from "./resume-notice.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const pluginRoot = dirname(here);
const hooksJson = JSON.parse(readFileSync(join(here, "hooks.json"), "utf8"));

function scratch(t) {
  const dir = mkdtempSync(join(tmpdir(), "dh-resume-notice-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

function scratchWithTmp(t) {
  const data = scratch(t);
  const tmp = join(data, "tmp");
  mkdirSync(tmp);
  return { data, env: { TMPDIR: tmp } };
}

function runNotice(dataRoot, input, script = join(here, "resume-notice.mjs")) {
  return spawnSync("node", [script, "--marker-root", dataRoot], { input, encoding: "utf8" });
}

function mark(root, session) {
  mkdirSync(join(root, SUBDIR), { recursive: true });
  writeFileSync(join(root, SUBDIR, `${session}.launched`), "");
}

const ctxFor = (markerRoot, extra = {}) => ({
  markerRoot,
  env: { TMPDIR: join(markerRoot, "no-such-tmp") },
  platform: "linux",
  ...extra,
});

test("a resume with the clean marker for this session gets the notice", (t) => {
  const root = scratch(t);
  mark(root, "sess-1");
  const out = decide({ session_id: "sess-1", source: "resume" }, ctxFor(root));
  assert.deepEqual(out, {
    hookSpecificOutput: { hookEventName: "SessionStart", additionalContext: NOTICE },
  });
  assert.match(NOTICE, /\/disk-hygiene:clean again/);
});

test("the notice bans Bash and PowerShell removal of audited paths and leaves Edit and Write alone", () => {
  for (const term of [
    /Bash or PowerShell command, directly or through a subagent,/,
    /deletes/,
    /moves to the Recycle Bin/,
    /moves elsewhere/,
    /overwrites/,
    /any path inside a directory a disk-hygiene audit scanned in this session/,
    /through a parent directory, glob or wildcard/,
    /whether or not the audit list is still visible/,
  ]) {
    assert.match(NOTICE, term, `names ${term}`);
  }
  assert.match(
    NOTICE,
    /hygiene\.py removal \(apply or handoff-apply\)/,
    "names the engine removal",
  );
  assert.match(NOTICE, /Edit and Write tools are outside this rule/, "exempts Edit and Write");
  assert.doesNotMatch(NOTICE, /through any tool/, "no longer bans every tool");
});

test("a resume without the marker stays quiet", (t) => {
  const root = scratch(t);
  assert.equal(decide({ session_id: "sess-1", source: "resume" }, ctxFor(root)), null);
  mark(root, "other-session");
  assert.equal(decide({ session_id: "sess-1", source: "resume" }, ctxFor(root)), null);
});

test("startup, clear and fork stay quiet even with the marker", (t) => {
  const root = scratch(t);
  mark(root, "sess-1");
  for (const source of ["startup", "clear", "fork", "compact", undefined]) {
    assert.equal(decide({ session_id: "sess-1", source }, ctxFor(root)), null, String(source));
  }
});

test("a missing or non-ASCII session id stays quiet", (t) => {
  const root = scratch(t);
  mark(root, "_");
  assert.equal(decide({ source: "resume" }, ctxFor(root)), null);
  assert.equal(decide({ session_id: "é", source: "resume" }, ctxFor(root)), null);
});

test("an unexpanded data placeholder falls back to the tmp candidate off Windows only", () => {
  const env = { TMPDIR: "/t" };
  assert.deepEqual(
    markerCandidates("s", { markerRoot: "${CLAUDE_PLUGIN_DATA}", env, platform: "linux" }),
    [join("/t", `disk-hygiene-${SUBDIR}`, "s.launched")],
  );
  assert.deepEqual(
    markerCandidates("s", { markerRoot: "${CLAUDE_PLUGIN_DATA}", env, platform: "win32" }),
    [],
  );
  assert.deepEqual(markerCandidates("a/b", { markerRoot: "/d", env, platform: "win32" }), [
    join("/d", SUBDIR, "a_b.launched"),
  ]);
});

function registered(event, needle) {
  const rows = hooksJson.hooks[event].flatMap((group) => group.hooks);
  const row = rows.find((h) => [h.command, ...(h.args ?? [])].join(" ").includes(needle));
  assert.ok(row, `${event} has a row naming ${needle}`);
  return row;
}

function run(row, dataRoot, payload, env = {}) {
  const sub = (a) =>
    a.replaceAll("${CLAUDE_PLUGIN_ROOT}", pluginRoot).replaceAll("${CLAUDE_PLUGIN_DATA}", dataRoot);
  const [cmd, args] = row.args
    ? [row.command, row.args.map(sub)]
    : ["bash", ["-c", sub(row.command)]];
  return spawnSync(cmd, args, {
    input: JSON.stringify(payload),
    encoding: "utf8",
    env: { ...process.env, ...env },
    timeout: 30000,
  });
}

test("the registered rows: the notice fires only after /disk-hygiene:clean expanded in that session", (t) => {
  const { data, env } = scratchWithTmp(t);
  const expansion = registered("UserPromptExpansion", "engine_context.py");
  const resume = registered("SessionStart", "resume-notice.mjs");
  assert.match(resume.command, /^sh "\$\{CLAUDE_PLUGIN_ROOT\}\/lib\/node-or-skip\.sh" /);

  const before = run(resume, data, { session_id: "sess-9", source: "resume" }, env);
  assert.equal(before.status, 0, before.stderr);
  assert.equal(before.stdout, "", "no marker yet: quiet");

  const expanded = run(
    expansion,
    data,
    {
      session_id: "sess-9",
      hook_event_name: "UserPromptExpansion",
      command_name: "disk-hygiene:clean",
    },
    env,
  );
  assert.equal(expanded.status, 0, expanded.stderr);
  assert.ok(
    existsSync(join(data, SUBDIR, "sess-9.launched")),
    "the expansion row wrote the marker",
  );

  const after = run(resume, data, { session_id: "sess-9", source: "resume" }, env);
  assert.equal(after.status, 0, after.stderr);
  assert.equal(JSON.parse(after.stdout).hookSpecificOutput.additionalContext, NOTICE);

  for (const payload of [
    { session_id: "sess-9", source: "startup" },
    { session_id: "sess-other", source: "resume" },
  ]) {
    const quiet = run(resume, data, payload, env);
    assert.equal(quiet.status, 0, quiet.stderr);
    assert.equal(quiet.stdout, "", JSON.stringify(payload));
  }
});

test("the registered rows: a model load of /disk-hygiene:clean arms the notice, another skill does not", (t) => {
  const { data, env } = scratchWithTmp(t);
  const skillRow = hooksJson.hooks.PreToolUse.find((group) => group.matcher === "Skill").hooks[0];
  const resume = registered("SessionStart", "resume-notice.mjs");
  const load = (skill) =>
    run(
      skillRow,
      data,
      {
        session_id: "sess-8",
        hook_event_name: "PreToolUse",
        tool_name: "Skill",
        tool_input: { skill },
      },
      env,
    );

  for (const other of ["repo-hygiene:clean", "disk-hygiene:audit"]) {
    const r = load(other);
    assert.equal(r.status, 0, r.stderr);
    assert.equal(r.stdout, "", `${other}: no permission decision`);
  }
  assert.ok(!existsSync(join(data, SUBDIR, "sess-8.launched")), "another skill wrote no marker");
  assert.equal(
    run(resume, data, { session_id: "sess-8", source: "resume" }, env).stdout,
    "",
    "no marker yet: quiet",
  );

  const loaded = load("disk-hygiene:clean");
  assert.equal(loaded.status, 0, loaded.stderr);
  assert.equal(loaded.stdout, "", "the Skill row makes no permission decision");
  assert.ok(existsSync(join(data, SUBDIR, "sess-8.launched")), "the Skill row wrote the marker");

  const after = run(resume, data, { session_id: "sess-8", source: "resume" }, env);
  assert.equal(after.status, 0, after.stderr);
  assert.equal(JSON.parse(after.stdout).hookSpecificOutput.additionalContext, NOTICE);
});

test("a launch through a symlinked plugin path still prints the notice", (t) => {
  const data = scratch(t);
  mark(data, "sess-link");
  const link = join(data, "plugin-link");
  symlinkSync(pluginRoot, link, "junction");
  const r = runNotice(
    data,
    JSON.stringify({ session_id: "sess-link", source: "resume" }),
    join(link, "hooks", "resume-notice.mjs"),
  );
  assert.equal(r.status, 0, r.stderr);
  assert.equal(JSON.parse(r.stdout).hookSpecificOutput.additionalContext, NOTICE);
});

test("a payload whose pipe stays open is handled without waiting for EOF", async (t) => {
  const data = scratch(t);
  mark(data, "sess-open");
  const child = spawn("node", [join(here, "resume-notice.mjs"), "--marker-root", data], {
    stdio: ["pipe", "pipe", "pipe"],
  });
  t.after(() => child.kill());
  let stdout = "";
  child.stdout.setEncoding("utf8").on("data", (c) => (stdout += c));
  child.stdin.write(JSON.stringify({ session_id: "sess-open", source: "resume" }));
  const started = Date.now();
  const code = await new Promise((res) => child.on("exit", res));
  assert.equal(code, 0);
  assert.ok(Date.now() - started < 5000, "exited well inside the 10 s hook timeout");
  assert.equal(JSON.parse(stdout).hookSpecificOutput.additionalContext, NOTICE);
});

test("a malformed payload exits 0 and prints nothing", () => {
  const r = runNotice("/nonexistent", "not json");
  assert.equal(r.status, 0);
  assert.equal(r.stdout, "");
});

test("SessionStart resume-notice row blocks the first turn and emits a single-line JSON object", (t) => {
  const row = hooksJson.hooks.SessionStart[0].hooks[0];
  assert.equal(row.async, undefined);
  const data = scratch(t);
  mark(data, "sess-row");
  const r = runNotice(data, JSON.stringify({ session_id: "sess-row", source: "resume" }));
  assert.equal(r.status, 0, r.stderr);
  const lines = r.stdout.trim().split("\n");
  assert.equal(lines.length, 1, "the hook must emit a single line");
  assert.equal(JSON.parse(lines[0]).hookSpecificOutput.additionalContext, NOTICE);
});
