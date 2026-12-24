import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { decide, MARKER } from "./route-read-gate.mjs";

const here = dirname(fileURLToPath(import.meta.url));
const read = (file_path, extra = {}) => ({
  tool_name: "Read",
  tool_input: { file_path },
  ...extra,
});

function outDir(t, marker = {}) {
  const tmp = mkdtempSync(join(tmpdir(), "route-read-gate-"));
  t.after(() => rmSync(tmp, { recursive: true, force: true }));
  const out = join(tmp, "pages");
  mkdirSync(join(out, "www-tbench-ai"), { recursive: true });
  writeFileSync(join(out, MARKER), JSON.stringify(marker));
  for (const f of ["leaderboard.md", "leaderboard.md.parsed.json", "leaderboard.md.records.json"]) {
    writeFileSync(join(out, "www-tbench-ai", f), "x");
  }
  writeFileSync(join(out, "manifest.json"), "{}");
  writeFileSync(join(tmp, "settings.json"), "{}");
  return { tmp, out };
}

test("the lead is denied a raw page, its .parsed.json sidecar and its records file under --out", (t) => {
  const { out } = outDir(t);
  for (const f of ["leaderboard.md", "leaderboard.md.parsed.json", "leaderboard.md.records.json"]) {
    assert.match(decide(read(join(out, "www-tbench-ai", f))), /board-reader/, f);
  }
  assert.match(decide(read(join(out, "missing-yet.md"))), /board-reader/);
});

test("a relative path, a dot-dot path or a symlink into --out is denied too", (t) => {
  const { tmp, out } = outDir(t);
  const file = join(out, "www-tbench-ai", "leaderboard.md.parsed.json");
  assert.match(decide(read(relative(tmp, file), { cwd: tmp })), /denied/);
  assert.match(
    decide(read(join(out, "www-tbench-ai", "..", "www-tbench-ai", "leaderboard.md"))),
    /denied/,
  );
  const link = join(tmp, "link.json");
  try {
    symlinkSync(file, link);
  } catch {
    t.skip("symlinks unavailable on this host");
    return;
  }
  assert.match(decide(read(link)), /denied/);
});

test("the manifest the marker names, files beside --out and normal repo files stay readable", (t) => {
  const { tmp, out } = outDir(t, { manifest: "manifest.json" });
  assert.equal(decide(read(join(out, "manifest.json"))), null);
  assert.equal(decide(read(join(tmp, "settings.json"))), null);
  assert.equal(decide(read(join(here, "hooks.json"))), null);
  assert.equal(decide(read(join(here, "..", "skills", "route", "SKILL.md"))), null);
});

test("a manifest not named by the marker is denied", (t) => {
  const { out } = outDir(t);
  assert.match(decide(read(join(out, "manifest.json"))), /denied/);
});

test("a subagent such as board-reader and other tools pass through", (t) => {
  const { out } = outDir(t);
  const page = join(out, "www-tbench-ai", "leaderboard.md");
  assert.equal(
    decide(read(page, { agent_id: "a1", agent_type: "multi-agent:board-reader" })),
    null,
  );
  assert.equal(decide({ tool_name: "Bash", tool_input: { command: `cat ${page}` } }), null);
  assert.equal(decide({ tool_name: "Read", tool_input: {} }), null);
});

test("the hook as registered prints a deny decision and stays silent on an allowed read", (t) => {
  const { out } = outDir(t);
  const hook = join(here, "route-read-gate.mjs");
  const run = (input) => spawnSync("node", [hook], { input, encoding: "utf8" });
  const denied = run(
    JSON.stringify(read(join(out, "www-tbench-ai", "leaderboard.md.parsed.json"))),
  );
  assert.equal(denied.status, 0);
  assert.equal(JSON.parse(denied.stdout).hookSpecificOutput.permissionDecision, "deny");
  assert.equal(run(JSON.stringify(read(join(here, "hooks.json")))).stdout, "");
  const garbage = run("not json");
  assert.equal(garbage.status, 0);
  assert.equal(garbage.stdout, "");
});

test("the route skill registers the gate as a skill-scoped Read PreToolUse hook", () => {
  const md = readFileSync(join(here, "..", "skills", "route", "SKILL.md"), "utf8");
  const front = md.split(/^---$/m)[1];
  const block = front.replace(/^\s*#.*\n/gm, "");
  assert.match(
    block,
    /hooks:\n\s+PreToolUse:\n\s+- matcher: "Read"\n\s+hooks:\n\s+- type: command\n\s+command: node\n\s+args: \["\$\{CLAUDE_PLUGIN_ROOT\}\/hooks\/route-read-gate\.mjs"\]/,
  );
});
