// test-scope: plugins/discipline/hooks/hooks.json plugins/discipline/hooks/sweep-all-write-guard.mjs plugins/discipline/scripts/sweep-audit-guard.mjs
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const pluginRoot = path.dirname(here);
const guardHook = path.join(here, "sweep-all-write-guard.mjs");
const guardCli = path.join(pluginRoot, "scripts", "sweep-audit-guard.mjs");
const hooksJson = JSON.parse(readFileSync(path.join(here, "hooks.json"), "utf8"));

function scratch(t) {
  const dir = mkdtempSync(path.join(tmpdir(), "discipline-guard-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  return dir;
}

function initRepo(dir) {
  const gitEnv = { ...process.env, GIT_CONFIG_NOSYSTEM: "1", GIT_CONFIG_GLOBAL: "/dev/null" };
  execFileSync("git", ["init", "-q", dir], { env: gitEnv });
  execFileSync("git", ["-C", dir, "config", "user.email", "test@example.com"], { env: gitEnv });
  execFileSync("git", ["-C", dir, "config", "user.name", "Test"], { env: gitEnv });
  writeFileSync(path.join(dir, "README.md"), "hello\n", "utf8");
  execFileSync("git", ["-C", dir, "add", "README.md"], { env: gitEnv });
  execFileSync("git", ["-C", dir, "commit", "-q", "-m", "init"], { env: gitEnv });
}

function runHook(payload, dataDir, extraEnv = {}) {
  const r = spawnSync(process.execPath, [guardHook], {
    input: typeof payload === "string" ? payload : JSON.stringify(payload),
    encoding: "utf8",
    env: { ...process.env, CLAUDE_PLUGIN_DATA: dataDir, ...extraEnv },
  });
  return {
    status: r.status,
    stdout: r.stdout,
    stderr: r.stderr,
    json: r.stdout.trim() ? JSON.parse(r.stdout) : null,
  };
}

function runCli(args, dataDir) {
  return spawnSync(process.execPath, [guardCli, ...args], {
    encoding: "utf8",
    env: { ...process.env, CLAUDE_PLUGIN_DATA: dataDir },
  });
}

test("hooks.json registers sweep-all-write-guard.mjs in exec form on write and shell tools", () => {
  const rows = hooksJson.hooks.PreToolUse;
  assert.equal(rows.length, 1);
  assert.equal(rows[0].matcher, "Write|Edit|NotebookEdit|MultiEdit|Bash|PowerShell");
  const hook = rows[0].hooks[0];
  assert.equal(hook.command, "node");
  assert.deepEqual(hook.args, ["${CLAUDE_PLUGIN_ROOT}/hooks/sweep-all-write-guard.mjs"]);
});

test("armed audit fork attempting Write, Edit, NotebookEdit, or MultiEdit is denied structurally", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const data = path.join(base, "data");
  initRepo(repo);

  const armed = runCli(["arm", "--cwd", repo], data);
  assert.equal(armed.status, 0, armed.stderr);

  for (const tool of ["Write", "Edit", "NotebookEdit", "MultiEdit"]) {
    const res = runHook(
      {
        session_id: "sess-1",
        agent_id: "fork-audit-1",
        cwd: repo,
        tool_name: tool,
        tool_input: { file_path: path.join(repo, "README.md"), content: "mutated" },
      },
      data,
    );
    assert.equal(res.status, 0, res.stderr);
    assert.equal(res.json?.hookSpecificOutput?.permissionDecision, "deny", `${tool} must be denied`);
    assert.match(res.json?.hookSpecificOutput?.permissionDecisionReason, /sweep-all audit write guard/);
  }
});

test("armed audit fork attempting mutating Bash or PowerShell commands is denied, while read-only inspection passes", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const data = path.join(base, "data");
  initRepo(repo);
  assert.equal(runCli(["arm", "--cwd", repo], data).status, 0);

  const blocked = [
    ["Bash", "echo hi > README.md"],
    ["Bash", "rm README.md"],
    ["Bash", "git commit -m test"],
    ["Bash", "sed -i 's/a/b/' README.md"],
    ["Bash", "python3 -c 'open(\"x\",\"w\").write(\"y\")'"],
    ["Bash", `node "${guardCli}" disarm --cwd "${repo}"`],
    ["PowerShell", "Set-Content -Path README.md -Value 'x'"],
    ["PowerShell", "Remove-Item README.md"],
  ];
  for (const [tool, command] of blocked) {
    const res = runHook(
      { session_id: "sess-1", agent_id: "fork-audit-2", cwd: repo, tool_name: tool, tool_input: { command } },
      data,
    );
    assert.equal(res.status, 0, res.stderr);
    assert.equal(res.json?.hookSpecificOutput?.permissionDecision, "deny", `${tool} "${command}" must be denied`);
  }

  const allowed = [
    ["Bash", "git status --short"],
    ["Bash", "git diff HEAD 2>/dev/null"],
    ["Bash", "ls -la"],
    ["Bash", "rg TODO . 2>&1"],
  ];
  for (const [tool, command] of allowed) {
    const res = runHook(
      { session_id: "sess-1", agent_id: "fork-audit-2", cwd: repo, tool_name: tool, tool_input: { command } },
      data,
    );
    assert.equal(res.status, 0, res.stderr);
    assert.equal(res.stdout, "", `${tool} "${command}" must be allowed`);
  }
});

test("main thread writes and normal non-audit writes pass through", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const otherRepo = path.join(base, "other");
  const data = path.join(base, "data");
  initRepo(repo);
  initRepo(otherRepo);

  const unarmed = runHook(
    {
      session_id: "sess-1",
      agent_id: "subagent-normal",
      cwd: repo,
      tool_name: "Write",
      tool_input: { file_path: path.join(repo, "README.md"), content: "ok" },
    },
    data,
  );
  assert.equal(unarmed.status, 0);
  assert.equal(unarmed.stdout, "");

  assert.equal(runCli(["arm", "--cwd", repo], data).status, 0);
  const mainThread = runHook(
    {
      session_id: "sess-1",
      cwd: repo,
      tool_name: "Write",
      tool_input: { file_path: path.join(repo, "README.md"), content: "ok" },
    },
    data,
  );
  assert.equal(mainThread.status, 0);
  assert.equal(mainThread.stdout, "");

  const unrelated = runHook(
    {
      session_id: "sess-1",
      agent_id: "other-agent",
      cwd: otherRepo,
      tool_name: "Write",
      tool_input: { file_path: path.join(otherRepo, "README.md"), content: "ok" },
    },
    data,
  );
  assert.equal(unrelated.status, 0);
  assert.equal(unrelated.stdout, "");
});

test("malformed payload fails closed while armed, and option disable turns hook off", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const data = path.join(base, "data");
  initRepo(repo);
  assert.equal(runCli(["arm", "--cwd", repo], data).status, 0);

  const bad = runHook("not-json", data);
  assert.equal(bad.status, 0);
  assert.equal(bad.json?.hookSpecificOutput?.permissionDecision, "deny");

  const disabled = runHook(
    { session_id: "sess-1", agent_id: "fork-1", cwd: repo, tool_name: "Write", tool_input: { file_path: path.join(repo, "README.md") } },
    data,
    { CLAUDE_PLUGIN_OPTION_SWEEP_ALL_WRITE_GUARD_ENABLED: "false" },
  );
  assert.equal(disabled.status, 0);
  assert.equal(disabled.stdout, "");
});

test("verify-and-disarm passes on clean tree, fails when tree mutated, and removes armed marker", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const data = path.join(base, "data");
  initRepo(repo);

  assert.equal(runCli(["arm", "--cwd", repo], data).status, 0);
  const clean = runCli(["verify-and-disarm", "--cwd", repo], data);
  assert.equal(clean.status, 0, clean.stderr);
  assert.match(clean.stdout, /verified-clean/);

  const afterDisarm = runHook(
    { session_id: "sess-1", agent_id: "sub-1", cwd: repo, tool_name: "Write", tool_input: { file_path: path.join(repo, "README.md") } },
    data,
  );
  assert.equal(afterDisarm.stdout, "");

  assert.equal(runCli(["arm", "--cwd", repo], data).status, 0);
  writeFileSync(path.join(repo, "README.md"), "mutated by rogue fork\n", "utf8");
  const dirty = runCli(["verify-and-disarm", "--cwd", repo], data);
  assert.equal(dirty.status, 1);
  assert.match(dirty.stderr, /working tree changed during audit fan-out/);
});

test("explicit --data-dir shares marker directory with PreToolUse hook even when Bash env lacks CLAUDE_PLUGIN_DATA", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const data = path.join(base, "discipline-data");
  const otherPluginData = path.join(base, "other-plugin-data");
  initRepo(repo);

  const envWithoutData = { ...process.env };
  delete envWithoutData.CLAUDE_PLUGIN_DATA;
  const armed = spawnSync(process.execPath, [guardCli, "arm", "--cwd", repo, "--data-dir", data], {
    encoding: "utf8",
    env: envWithoutData,
  });
  assert.equal(armed.status, 0, armed.stderr);

  const denied = runHook(
    {
      session_id: "sess-1",
      agent_id: "fork-audit-1",
      cwd: repo,
      tool_name: "Write",
      tool_input: { file_path: path.join(repo, "README.md"), content: "mutated" },
    },
    data,
  );
  assert.equal(denied.status, 0, denied.stderr);
  assert.equal(denied.json?.hookSpecificOutput?.permissionDecision, "deny");

  const disarmed = spawnSync(process.execPath, [guardCli, "verify-and-disarm", "--cwd", repo, "--data-dir", data], {
    encoding: "utf8",
    env: { ...process.env, CLAUDE_PLUGIN_DATA: otherPluginData },
  });
  assert.equal(disarmed.status, 0, disarmed.stderr);
  assert.match(disarmed.stdout, /verified-clean/);
});

test("verify-and-disarm catches overwriting an existing untracked file", (t) => {
  const base = scratch(t);
  const repo = path.join(base, "repo");
  const data = path.join(base, "data");
  initRepo(repo);
  const draft = path.join(repo, "draft.md");
  writeFileSync(draft, "original draft\n", "utf8");

  assert.equal(runCli(["arm", "--cwd", repo, "--data-dir", data], "").status, 0);
  const stillClean = runCli(["verify-and-disarm", "--cwd", repo, "--data-dir", data], "");
  assert.equal(stillClean.status, 0, stillClean.stderr);

  assert.equal(runCli(["arm", "--cwd", repo, "--data-dir", data], "").status, 0);
  writeFileSync(draft, "overwritten draft\n", "utf8");
  const mutated = runCli(["verify-and-disarm", "--cwd", repo, "--data-dir", data], "");
  assert.equal(mutated.status, 1);
  assert.match(mutated.stderr, /working tree changed during audit fan-out/);
});

test("markerDir fallback never writes under os.tmpdir() and uses user-private XDG/HOME cache dir", async (t) => {
  const { markerDir } = await import("../scripts/sweep-audit-guard.mjs");
  const base = scratch(t);
  const fakeHome = path.join(base, "home");
  const fakeState = path.join(base, "state");
  const fromState = markerDir({ XDG_STATE_HOME: fakeState, HOME: fakeHome, TMPDIR: "/tmp" });
  assert.equal(fromState, path.join(fakeState, "discipline", "sweep-all-audit"));
  const fromHome = markerDir({ HOME: fakeHome, TMPDIR: "/tmp" });
  assert.equal(fromHome, path.join(fakeHome, ".cache", "discipline", "sweep-all-audit"));
});

test("markerDir takes the first usable source in order and skips unexpanded placeholders", async (t) => {
  const { markerDir } = await import("../scripts/sweep-audit-guard.mjs");
  const base = scratch(t);
  const at = (name) => path.join(base, name);
  const env = {
    CLAUDE_PLUGIN_DATA: at("plugin-data"),
    XDG_STATE_HOME: at("state"),
    XDG_CACHE_HOME: at("cache"),
    LOCALAPPDATA: at("local"),
    HOME: at("home"),
  };
  assert.equal(markerDir(env, at("override"), at("data")), at("override"));
  assert.equal(markerDir(env, "", at("data")), path.join(at("data"), "sweep-all-audit"));
  for (const [key, suffix] of [
    ["CLAUDE_PLUGIN_DATA", []],
    ["XDG_STATE_HOME", ["discipline"]],
    ["XDG_CACHE_HOME", ["discipline"]],
    ["LOCALAPPDATA", ["discipline"]],
  ]) {
    assert.equal(markerDir(env, "", "${CLAUDE_PLUGIN_DATA}"), path.join(env[key], ...suffix, "sweep-all-audit"), key);
    env[key] = "${UNEXPANDED}";
  }
  assert.equal(markerDir(env), path.join(at("home"), ".cache", "discipline", "sweep-all-audit"));
});

test("a relative tool path is resolved against the payload cwd", async (t) => {
  const { evaluateToolCall, normalizeCwd } = await import("../scripts/sweep-audit-guard.mjs");
  const base = scratch(t);
  const markers = [{ realCwd: normalizeCwd(path.join(base, "armed")) }];
  const call = (cwd, filePath) =>
    evaluateToolCall({ agent_id: "a", cwd, tool_name: "Write", tool_input: { file_path: filePath } }, markers);
  assert.match(call(path.join(base, "other"), "../armed/x.md"), /Write is denied/);
  assert.equal(call(path.join(base, "other"), "x.md"), null);
  assert.equal(call("", "x.md"), null);
  assert.match(call("", path.join(base, "armed", "x.md")), /Write is denied/);
});
