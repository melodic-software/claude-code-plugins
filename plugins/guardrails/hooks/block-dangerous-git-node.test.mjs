// test-scope: plugins/guardrails/core/*.mjs
// test-scope: plugins/guardrails/hooks/block-dangerous-git.mjs plugins/guardrails/hooks/session-attended.mjs plugins/guardrails/hooks/session-attended.env
// test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/guard-requires.sh plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-git-parse.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-output.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-shell-words.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/hook-telemetry.sh plugins/guardrails/hooks/refuse.sh plugins/guardrails/hooks/session-attended.sh
// test-scope: plugins/guardrails/lib/powershell/ps-command.sh
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { chmodSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { after, before, describe, test } from "node:test";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM ??= "1";

const HOOK_DIR = import.meta.dirname;
const NODE_HOOK = path.join(HOOK_DIR, "block-dangerous-git.mjs");
const BASH_HOOK = path.join(HOOK_DIR, "block-dangerous-git.sh");
const SHA1_OID = "0123456789abcdef0123456789abcdef01234567";
const SHA256_OID = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";

const cleanGitEnv = {
  ...process.env,
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_NOSYSTEM: "1",
};

function baseEnv(overrides = {}) {
  const env = Object.fromEntries(
    Object.entries(cleanGitEnv).filter(
      ([k]) =>
        !k.startsWith("CLAUDE_PLUGIN_OPTION_") &&
        !k.startsWith("CLAUDE_CODE_") &&
        k !== "GUARDRAILS_SESSION_UNWATCHED" &&
        k !== "HOOK_TELEMETRY_SINK" &&
        k !== "CLAUDE_PROJECT_DIR",
    ),
  );
  return { ...env, CLAUDE_CODE_SESSION_ATTENDED: "0", ...overrides };
}

function runHook(hookKind, payload, cwd, envOverrides = {}) {
  const cmd = hookKind === "node" ? process.execPath : "bash";
  const arg = hookKind === "node" ? NODE_HOOK : BASH_HOOK;
  const input = typeof payload === "string" ? payload : JSON.stringify(payload);
  return spawnSync(cmd, [arg], {
    cwd,
    input,
    encoding: "utf8",
    env: baseEnv(envOverrides),
  });
}

describe("hooks/block-dangerous-git.mjs adapter and parity with block-dangerous-git.sh", () => {
  let workDir;
  let tempScratchRoot;
  let repoSha1;
  let repoSha256;
  let repoScratch;

  before(() => {
    const repoTop = execFileSync("git", ["-C", HOOK_DIR, "rev-parse", "--show-toplevel"], {
      encoding: "utf8",
    }).trim();
    mkdirSync(path.join(repoTop, ".work"), { recursive: true });
    workDir = mkdtempSync(path.join(repoTop, ".work", "bdg-node-test-"));
    tempScratchRoot = mkdtempSync(path.join(tmpdir(), "bdg-node-scratch-"));

    repoSha1 = path.join(workDir, "repo-sha1");
    repoSha256 = path.join(workDir, "repo-sha256");
    repoScratch = path.join(tempScratchRoot, "scratch");
    mkdirSync(repoSha1, { recursive: true });
    mkdirSync(repoSha256, { recursive: true });
    mkdirSync(repoScratch, { recursive: true });

    execFileSync("git", ["init", "-q", "--object-format=sha1", repoSha1], { env: cleanGitEnv });
    execFileSync("git", ["init", "-q", "--object-format=sha256", repoSha256], { env: cleanGitEnv });
    execFileSync("git", ["init", "-q", "--object-format=sha1", repoScratch], { env: cleanGitEnv });
  });

  after(() => {
    if (workDir) rmSync(workDir, { recursive: true, force: true });
    if (tempScratchRoot) rmSync(tempScratchRoot, { recursive: true, force: true });
  });

  test("honors kill switch, allow-list, unpinned_lease, attended ask, and unwatched deny", () => {
    const payload = {
      tool_name: "Bash",
      cwd: repoSha1,
      tool_input: { command: "git reset --hard" },
    };

    const off = runHook("node", payload, repoSha1, {
      CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ENABLED: "false",
    });
    assert.equal(off.status, 0);
    assert.equal(off.stdout, "");

    const allowed = runHook("node", payload, repoSha1, {
      CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "reset-hard",
    });
    assert.equal(allowed.status, 0);

    const asked = runHook("node", payload, repoSha1, {
      CLAUDE_CODE_SESSION_ATTENDED: "1",
      CLAUDE_CODE_ENTRYPOINT: "cli",
    });
    assert.equal(asked.status, 0);
    const askDoc = JSON.parse(asked.stdout);
    assert.equal(askDoc.hookSpecificOutput.hookEventName, "PreToolUse");
    assert.equal(askDoc.hookSpecificOutput.permissionDecision, "ask");
    assert.match(
      askDoc.hookSpecificOutput.permissionDecisionReason,
      /git reset --hard discards uncommitted work/,
    );

    const headlessDeny = runHook("node", payload, repoSha1, {
      CLAUDE_CODE_SESSION_ATTENDED: "1",
      CLAUDE_CODE_ENTRYPOINT: "sdk-cli",
    });
    assert.equal(headlessDeny.status, 2);
    assert.equal(headlessDeny.stdout, "");

    const unwatched = runHook("node", payload, repoSha1, {
      CLAUDE_CODE_SESSION_ATTENDED: "1",
      CLAUDE_CODE_ENTRYPOINT: "cli",
      GUARDRAILS_SESSION_UNWATCHED: "1",
    });
    assert.equal(unwatched.status, 2);
    assert.match(unwatched.stderr, /Nobody is watching this session/);
    assert.match(unwatched.stderr, /report this command:\ngit reset --hard/);
  });

  test("fails closed on NUL byte and unparsable JSON payloads", () => {
    const nul = runHook(
      "node",
      { tool_name: "Bash", cwd: repoSha1, tool_input: { command: "git status\0" } },
      repoSha1,
    );
    assert.equal(nul.status, 2);
    assert.match(nul.stderr, /NUL byte/);

    const badJson = runHook("node", "{not json", repoSha1);
    assert.equal(badJson.status, 2);
    assert.match(badJson.stderr, /could not be parsed/);

    const empty = runHook("node", "", repoSha1);
    assert.equal(empty.status, 0);
  });

  test("emits telemetry matching docs/contracts/hook-telemetry/data/block-dangerous-git.schema.json", async () => {
    const outFile = path.join(workDir, "telemetry.jsonl");
    const sinkPath = path.join(workDir, "sink.sh");
    writeFileSync(sinkPath, `#!/usr/bin/env bash\ncat >> "${outFile}"\n`);
    chmodSync(sinkPath, 0o755);

    const payload = {
      session_id: "sess-1",
      tool_use_id: "toolu_1",
      tool_name: "Bash",
      cwd: repoSha1,
      tool_input: { command: "git push --force origin main" },
    };
    const res = runHook("node", payload, repoSha1, { HOOK_TELEMETRY_SINK: sinkPath });
    assert.equal(res.status, 2);

    let line = "";
    for (let i = 0; i < 100; i++) {
      try {
        line = readFileSync(outFile, "utf8").trim();
        if (line) break;
      } catch {}
      await new Promise((r) => setTimeout(r, 20));
    }
    assert.ok(line, "telemetry sink should receive an event");
    const ev = JSON.parse(line);
    assert.equal(ev.schema_version, "1.1");
    assert.equal(ev.hook, "block-dangerous-git");
    assert.equal(ev.hook_event, "PreToolUse");
    assert.equal(ev.status, "blocked");
    assert.equal(ev.session_id, "sess-1");
    assert.equal(ev.tool_use_id, "toolu_1");
    assert.deepEqual(ev.data, { tool: "Bash", subject: "Bash:git", form: "push-force" });
  });

  test("byte-for-byte parity with block-dangerous-git.sh across full command matrix", () => {
    const cases = [
      { cmd: "git status --short" },
      { cmd: "git push origin main" },
      { cmd: "git push --force origin main" },
      { cmd: "git push -f origin main" },
      { cmd: "git push -uf origin main" },
      { cmd: "git push origin +HEAD:main" },
      { cmd: "git push origin :feature" },
      { cmd: "git push origin :" },
      { cmd: "git push --mirror backup" },
      { cmd: "git push --m backup" },
      { cmd: "git push --dry-run --force origin main" },
      { cmd: "git push --dry-run --no-dry-run --force origin main" },
      { cmd: "git push --force-with-lease" },
      { cmd: "git push --force-with-lease=main origin main" },
      { cmd: "git push --force-with-lease=main:origin/main origin main" },
      { cmd: `git push --force-with-lease=main:${SHA1_OID} origin main` },
      { cmd: `git push --force-with-lease=main:${SHA256_OID} origin main` },
      { cmd: `git -C ${repoSha256} push --force-with-lease=main:${SHA256_OID} origin main` },
      { cmd: `git -C ${repoSha256} push --force-with-lease=main:${SHA1_OID} origin main` },
      { cmd: "git push --force-with-lease --force-if-includes origin main" },
      {
        cmd: "git push --force-with-lease --force-if-includes origin main",
        env: { CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE: "block" },
      },
      { cmd: "git push --force-with-lease=main: origin main" },
      { cmd: "git push --force-with-lease=main:origin/main --no-force-with-lease origin main" },
      { cmd: "git reset --hard" },
      { cmd: "git reset --h HEAD" },
      { cmd: "git reset --soft HEAD~1" },
      { cmd: "git reset -- --hard" },
      { cmd: "git reset --hard", cwd: repoScratch },
      { cmd: "git clean -fdx" },
      { cmd: "git clean -fen" },
      { cmd: "git clean -nef" },
      { cmd: "git clean -fdx", cwd: repoScratch },
      { cmd: "git checkout ." },
      { cmd: "git checkout :/" },
      { cmd: "git checkout -- :!README.md" },
      { cmd: "git checkout -f main" },
      { cmd: "git checkout .github/workflows" },
      { cmd: "git checkout --pathspec-from-file=paths" },
      { cmd: "git switch -f main" },
      { cmd: "git switch --discard-changes main" },
      { cmd: "git restore ." },
      { cmd: "git restore --staged ." },
      { cmd: "git restore --staged --worktree ." },
      { cmd: "git restore --pathspec-from-file paths" },
      { cmd: "env -S '-v git push --force origin main'" },
      { cmd: "sudo -u root git reset --hard" },
      { cmd: "bash -c 'git clean -fd'" },
      { cmd: "GIT=git; $GIT reset --hard origin/main" },
      { cmd: '"$(which git)" push --force' },
      { cmd: "git -c alias.fp='push --force' fp origin main" },
      { cmd: "git -c alias.nuke='!git reset --hard' nuke" },
      { cmd: "git --config-env=alias.fp=FP fp" },
      { cmd: "$'git\\0ignored' push --force origin main" },
      { cmd: "$'git\\x00ignored' push --force origin main" },
      { cmd: "$'git\\u0000ignored' push --force origin main" },
      { cmd: "$'git\\U00000000ignored' push --force origin main" },
      { cmd: "printf '%s' $'\\UFFFFFFFF'; git push --force origin main" },
      { cmd: "printf '%s' $'\\uD800'; git push --force origin main" },
      { cmd: 'echo "git push --force is banned"' },
      {
        cmd: "git reset --hard",
        env: { CLAUDE_CODE_SESSION_ATTENDED: "1", CLAUDE_CODE_ENTRYPOINT: "cli" },
      },
      {
        cmd: "git reset --hard",
        env: {
          CLAUDE_CODE_SESSION_ATTENDED: "1",
          CLAUDE_CODE_ENTRYPOINT: "cli",
          GUARDRAILS_SESSION_UNWATCHED: "1",
        },
      },
      { tool: "PowerShell", cmd: "iex 'git push --force origin main'" },
      { tool: "PowerShell", cmd: "Invoke-Expression 'git reset --hard'" },
      { tool: "PowerShell", cmd: "& 'git' push --force origin main" },
      { tool: "PowerShell", cmd: "pwsh -Command 'git push --force'" },
      { tool: "PowerShell", cmd: "cmd /c 'git reset --hard'" },
      { tool: "PowerShell", cmd: "git push --force origin main" },
      { tool: "PowerShell", cmd: "git.exe reset --hard" },
      { tool: "PowerShell", cmd: "Get-ChildItem | Select-Object Name" },
      { tool: "PowerShell", cmd: "git status --short" },
      { tool: "PowerShell", cmd: "$(git rev-parse --short HEAD)" },
      { tool: "PowerShell", cmd: "$(git push --force origin main)" },
      {
        tool: "PowerShell",
        cmd: "iex 'Write-Host hi'; git reset --hard",
        env: { CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "ps-unparsable-dynamic-invocation" },
      },
      {
        tool: "PowerShell",
        cmd: "iex 'Write-Host hi'",
        env: { CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "ps-unparsable-dynamic-invocation" },
      },
      {
        tool: "PowerShell",
        cmd: "iex 'git push --force'",
        env: {
          CLAUDE_CODE_SESSION_ATTENDED: "1",
          CLAUDE_CODE_ENTRYPOINT: "cli",
          GUARDRAILS_SESSION_UNWATCHED: "1",
        },
      },
      { tool: "PowerShell", cmd: "git status\rgit push --force" },
    ];

    for (const c of cases) {
      const dir = c.cwd ?? repoSha1;
      const tool = c.tool ?? "Bash";
      const payload = { tool_name: tool, cwd: dir, tool_input: { command: c.cmd } };
      const nodeRes = runHook("node", payload, dir, c.env);
      const bashRes = runHook("bash", payload, dir, c.env);
      assert.equal(nodeRes.status, bashRes.status, `exit status mismatch for (${tool}): ${c.cmd}`);
      assert.equal(
        nodeRes.stdout.trim(),
        bashRes.stdout.trim(),
        `stdout mismatch for (${tool}): ${c.cmd}`,
      );
      assert.equal(
        nodeRes.stderr.trim(),
        bashRes.stderr.trim(),
        `stderr mismatch for (${tool}): ${c.cmd}`,
      );
    }
  });
});
