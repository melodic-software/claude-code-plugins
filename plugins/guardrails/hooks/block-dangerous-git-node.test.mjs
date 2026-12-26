// test-scope: lib/hook-bash-bind.jq
// test-scope: plugins/guardrails/core/*.mjs
// test-scope: plugins/guardrails/hooks/block-dangerous-git.mjs
// test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/command-folders.jq plugins/guardrails/hooks/command-folders.sh plugins/guardrails/hooks/dangerous-git-local-source.sh plugins/guardrails/hooks/discard-loss.sh plugins/guardrails/hooks/guard-requires.sh plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-bash-parse.jq plugins/guardrails/hooks/hook-git-parse.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-output.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-shell-words.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/hook-telemetry.sh plugins/guardrails/hooks/pinned-lease.sh plugins/guardrails/hooks/refuse.sh
// test-scope: plugins/guardrails/lib/powershell/ps-command.sh plugins/guardrails/lib/powershell/ps-git-reads.sh
import assert from "node:assert/strict";
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { once } from "node:events";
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
const FORGE_URL = "https://github.com/melodic-software/claude-code-plugins.git";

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

function runBoth(tool, command, cwd, envOverrides) {
  const payload = { tool_name: tool, cwd, tool_input: { command } };
  return {
    nodeRes: runHook("node", payload, cwd, envOverrides),
    bashRes: runHook("bash", payload, cwd, envOverrides),
  };
}

describe("hooks/block-dangerous-git.mjs adapter and parity with block-dangerous-git.sh", () => {
  let workDir;
  let tempScratchRoot;
  let repoSha1;
  let repoSha256;
  let repoScratch;
  let lps;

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
    for (const repo of [repoSha1, repoSha256]) {
      writeFileSync(path.join(repo, "tracked"), "one\n");
      execFileSync("git", ["-C", repo, "add", "tracked"], { env: cleanGitEnv });
      writeFileSync(path.join(repo, "tracked"), "two\n");
      writeFileSync(path.join(repo, "untracked"), "new\n");
    }

    lps = path.join(workDir, "local-source");
    const git = (...args) => execFileSync("git", args, { env: cleanGitEnv, encoding: "utf8" });
    for (const name of [
      "full",
      "shallow-blobless",
      "shallow",
      "blobless",
      "my clone",
      "my full",
      "consumer",
      "consumer-fetchall",
      "consumer-many",
      "consumer-32",
    ]) {
      const dir = path.join(lps, name);
      git("init", "-q", dir);
      git(
        "-C",
        dir,
        "-c",
        "user.name=t",
        "-c",
        "user.email=t@example.invalid",
        "commit",
        "-q",
        "--allow-empty",
        "-m",
        "init",
      );
    }
    for (const name of ["shallow-blobless", "shallow", "my clone"]) {
      const dir = path.join(lps, name);
      writeFileSync(path.join(dir, ".git", "shallow"), git("-C", dir, "rev-parse", "HEAD"));
    }
    for (const name of ["shallow-blobless", "blobless"]) {
      const dir = path.join(lps, name);
      git("-C", dir, "config", "core.repositoryformatversion", "1");
      git("-C", dir, "config", "extensions.partialClone", "origin");
      git("-C", dir, "config", "remote.origin.url", FORGE_URL);
      git("-C", dir, "config", "remote.origin.promisor", "true");
      git("-C", dir, "config", "remote.origin.partialclonefilter", "blob:none");
    }
    const consumer = path.join(lps, "consumer");
    git("-C", consumer, "remote", "add", "origin", path.join(lps, "full"));
    git("-C", consumer, "remote", "add", "local", path.join(lps, "shallow-blobless"));
    git("-C", consumer, "remote", "add", "forge", FORGE_URL);
    git("-C", consumer, "remote", "add", "rel", "../shallow-blobless");
    git("-C", consumer, "remote", "add", "rel-full", "../full");
    git("-C", consumer, "config", "remotes.grp", "forge local");
    git("-C", consumer, "config", "remotes.safegrp", "forge origin");
    mkdirSync(path.join(consumer, "sub", "deep"), { recursive: true });

    const consumerFetchAll = path.join(lps, "consumer-fetchall");
    git("-C", consumerFetchAll, "remote", "add", "origin", path.join(lps, "full"));
    git("-C", consumerFetchAll, "remote", "add", "local", path.join(lps, "shallow-blobless"));
    git("-C", consumerFetchAll, "remote", "add", "forge", FORGE_URL);
    git("-C", consumerFetchAll, "config", "fetch.all", "true");

    const consumerMany = path.join(lps, "consumer-many");
    for (let i = 1; i <= 35; i++) {
      git("-C", consumerMany, "remote", "add", `r${i}`, FORGE_URL);
    }
    const consumer32 = path.join(lps, "consumer-32");
    for (let i = 1; i <= 32; i++) {
      git("-C", consumer32, "remote", "add", `r${i}`, FORGE_URL);
    }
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

    for (const attended of ["1", "0"]) {
      const denied = runHook("node", payload, repoSha1, {
        CLAUDE_CODE_SESSION_ATTENDED: attended,
        CLAUDE_CODE_ENTRYPOINT: "cli",
      });
      assert.equal(denied.status, 2);
      assert.equal(denied.stdout, "");
      assert.match(denied.stderr, /git reset --hard discards uncommitted work/);
      assert.match(denied.stderr, /with the ! prefix:\n! git reset --hard\n$/);
    }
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

  test("emits telemetry matching schemas/hook-telemetry/data/block-dangerous-git.schema.json", async () => {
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

  test("reset --soft <remote-ref> matches bash parity", () => {
    for (const cmd of [
      "git reset --soft origin/main",
      "git reset --s origin/main",
      "git reset --soft refs/remotes/origin/main",
      "git reset --soft remotes/origin/main",
      "git reset --soft @{u}",
      "git reset --soft HEAD~1",
    ]) {
      const { nodeRes, bashRes } = runBoth("Bash", cmd, repoSha1);
      assert.equal(nodeRes.status, bashRes.status, `exit parity for: ${cmd}`);
      assert.equal(nodeRes.stderr, bashRes.stderr, `stderr parity for: ${cmd}`);
    }
  });

  test("refuses a clone or fetch from a local shallow or partial clone and allows other sources", () => {
    const sb = path.join(lps, "shallow-blobless");
    const consumer = path.join(lps, "consumer");
    const dst = path.join(lps, "dst");
    const verdict = (cmd, cwd = repoSha1, env = {}) => {
      const res = runHook(
        "node",
        { tool_name: "Bash", cwd, tool_input: { command: cmd } },
        cwd,
        env,
      );
      return { status: res.status, stderr: res.stderr };
    };
    for (const cmd of [
      `git clone ${sb} ${dst}`,
      `git clone file://${sb} ${dst}`,
      `git clone --filter=blob:none ${sb} ${dst}`,
      `git clone -q --filter=blob:none --no-checkout file://${sb} ${dst}`,
      `git clone ${path.join(lps, "shallow")} ${dst}`,
      `git clone ${path.join(lps, "blobless")} ${dst}`,
      `git clone -b main ${sb} ${dst}`,
      `git clone --dep 1 ${sb} ${dst}`,
      `git clone --br main ${sb} ${dst}`,
      `git clone file://${lps}/my%20clone ${dst}`,
      `git clone file://localhost${lps}/my%20clone ${dst}`,
      `git -C ${lps} clone shallow-blobless dst`,
    ]) {
      const res = verdict(cmd);
      assert.equal(res.status, 2, `refused: ${cmd}`);
      assert.match(
        res.stderr,
        /Clone or fetch from the forge URL \(https:\/\/ or ssh:\/\/\) instead/,
      );
    }
    for (const cmd of [
      "git fetch local",
      "git fetch --dep 1 local",
      "git fetch --al",
      "git fetch --mu forge local",
      "git fetch -m forge local",
      "git fetch grp",
      "git fetch --multiple grp",
      "git pull local main",
      "git pull --str ours local main",
      `git fetch ${sb} main`,
      `git fetch file://${lps}/my%20clone main`,
      "git fetch --all",
    ]) {
      assert.equal(verdict(cmd, consumer).status, 2, `refused in the consumer: ${cmd}`);
    }
    const consumerSub = path.join(consumer, "sub", "deep");
    assert.equal(
      verdict("git fetch rel", consumerSub).status,
      2,
      "relative remote URL from subdir refused",
    );
    assert.equal(
      verdict("git pull rel main", consumerSub).status,
      2,
      "relative remote pull from subdir refused",
    );
    assert.equal(
      verdict(`git -C ${consumerSub} fetch rel`).status,
      2,
      "-C subdir relative remote refused",
    );
    assert.equal(
      verdict("git fetch rel-full", consumerSub).status,
      0,
      "relative full remote from subdir allowed",
    );
    const consumerFetchAll = path.join(lps, "consumer-fetchall");
    assert.equal(
      verdict("git fetch", consumerFetchAll).status,
      2,
      "fetch.all=true bare fetch refused",
    );
    assert.equal(
      verdict("git pull", consumerFetchAll).status,
      2,
      "fetch.all=true bare pull refused",
    );
    assert.equal(
      verdict("git fetch --no-all", consumerFetchAll).status,
      0,
      "fetch.all=true with --no-all allowed",
    );
    assert.equal(
      verdict("git fetch forge", consumerFetchAll).status,
      0,
      "fetch.all=true with explicit forge allowed",
    );
    const consumerMany = path.join(lps, "consumer-many");
    const manyRes = verdict("git fetch --all", consumerMany);
    assert.equal(manyRes.status, 2, "fetch --all over 32 remotes refused");
    assert.match(manyRes.stderr, /over 32 remotes/);
    assert.equal(
      verdict("git fetch --all", consumerMany, {
        CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "local-partial-source",
      }).status,
      0,
      "over-cap fetch allowed with local-partial-source allow token",
    );
    assert.equal(
      verdict("git fetch --all", path.join(lps, "consumer-32")).status,
      0,
      "32 clean remotes allowed",
    );
    const fetchErr = verdict("git fetch local", consumer).stderr;
    assert.ok(
      fetchErr.includes(`git fetch reads from ${sb}, a local shallow and partial clone.`),
      `the refusal names the remote's resolved URL and its kind: ${fetchErr}`,
    );
    for (const cmd of [
      `git clone ${path.join(lps, "full")} ${dst}`,
      `git clone --filter=blob:none file://${path.join(lps, "full")} ${dst}`,
      `git clone file://${lps}/my%20full ${dst}`,
      `git clone ${FORGE_URL} ${dst}`,
      `git clone git@github.com:melodic-software/claude-code-plugins.git ${dst}`,
    ]) {
      assert.equal(verdict(cmd).status, 0, `allowed: ${cmd}`);
    }
    for (const cmd of ["git fetch forge", "git fetch", "git fetch safegrp"]) {
      assert.equal(verdict(cmd, consumer).status, 0, `allowed in the consumer: ${cmd}`);
    }
    assert.equal(
      verdict(`git clone ${FORGE_URL} .`, sb).status,
      0,
      "a forge clone into a shallow cwd is allowed",
    );
    assert.equal(
      verdict("git fetch local", consumer, {
        CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "local-partial-source",
      }).status,
      0,
      "the local-partial-source allow token lifts the refusal",
    );
  });

  test("honors a fractional stdin_read_timeout", async () => {
    const child = spawn(process.execPath, [NODE_HOOK], {
      cwd: repoSha1,
      env: baseEnv({ CLAUDE_PLUGIN_OPTION_STDIN_READ_TIMEOUT: "30.5" }),
      stdio: ["pipe", "ignore", "ignore"],
    });
    child.stdin.on("error", () => {});
    const exited = once(child, "exit");
    const payload = JSON.stringify({
      tool_name: "Bash",
      cwd: repoSha1,
      tool_input: { command: "git status" },
    });
    await new Promise((resolve) => child.stdin.write(" ".repeat(1 << 20), resolve));
    const late = setTimeout(() => child.stdin.end(payload), 5000);
    const [status] = await exited;
    clearTimeout(late);
    assert.equal(status, 0);
  });

  test("byte-for-byte parity with block-dangerous-git.sh across full command matrix", () => {
    const lpsSb = path.join(lps, "shallow-blobless");
    const lpsConsumer = path.join(lps, "consumer");
    const lpsDst = path.join(lps, "dst");
    const cases = [
      { cmd: `git clone ${lpsSb} ${lpsDst}` },
      { cmd: `git clone -q --filter=blob:none --no-checkout file://${lpsSb} ${lpsDst}` },
      { cmd: `git clone ${path.join(lps, "shallow")} ${lpsDst}` },
      { cmd: `git clone ${path.join(lps, "blobless")} ${lpsDst}` },
      { cmd: `git clone --depth 1 -b main -- ${lpsSb} ${lpsDst}` },
      { cmd: `git -C ${lps} clone shallow-blobless dst` },
      { cmd: `git clone ${path.join(lps, "full")} ${lpsDst}` },
      { cmd: `git clone ${FORGE_URL} ${lpsDst}` },
      { cmd: `git clone ext::ssh ${lpsDst}` },
      { cmd: `git clone /${lpsSb} ${lpsDst}` },
      { cmd: "git fetch -- --no-get-url", cwd: lpsConsumer },
      { cmd: "git fetch -j 4 local", cwd: lpsConsumer },
      { cmd: "git pull -s ours local main", cwd: lpsConsumer },
      { cmd: "git fetch --multiple", cwd: lpsConsumer },
      { cmd: "git pull . main", cwd: lpsSb },
      { cmd: `git clone --filter=blob:none file://${lpsSb} ${lpsDst}`, cwd: lpsSb },
      { cmd: `git -C ${lpsSb} clone . ${lpsDst}` },
      { cmd: `git clone ~/shallow-blobless ${lpsDst}`, env: { HOME: lps } },
      { cmd: "git fetch local", cwd: lpsConsumer },
      { cmd: "git pull --rebase local main", cwd: lpsConsumer },
      { cmd: "git fetch --all", cwd: lpsConsumer },
      { cmd: "git fetch --multiple forge local", cwd: lpsConsumer },
      { cmd: `git fetch file://${lpsSb}`, cwd: lpsConsumer },
      { cmd: "git fetch", cwd: lpsConsumer },
      { cmd: "git fetch forge", cwd: lpsConsumer },
      { cmd: `git clone --dep 1 ${lpsSb} ${lpsDst}` },
      { cmd: `git clone --br main ${lpsSb} ${lpsDst}` },
      { cmd: `git clone file://${lps}/my%20clone ${lpsDst}` },
      { cmd: `git clone file://localhost${lps}/my%20clone ${lpsDst}` },
      { cmd: `git clone file://${lps}/my%20full ${lpsDst}` },
      { cmd: "git fetch --dep 1 local", cwd: lpsConsumer },
      { cmd: "git fetch --al", cwd: lpsConsumer },
      { cmd: "git fetch --mu forge local", cwd: lpsConsumer },
      { cmd: "git fetch -m forge local", cwd: lpsConsumer },
      { cmd: "git pull --str ours local main", cwd: lpsConsumer },
      { cmd: "git fetch grp", cwd: lpsConsumer },
      { cmd: "git fetch --multiple grp", cwd: lpsConsumer },
      { cmd: "git fetch safegrp", cwd: lpsConsumer },
      { cmd: "git fetch", cwd: path.join(lps, "consumer-fetchall") },
      { cmd: "git pull", cwd: path.join(lps, "consumer-fetchall") },
      { cmd: "git fetch --no-all", cwd: path.join(lps, "consumer-fetchall") },
      { cmd: "git fetch forge", cwd: path.join(lps, "consumer-fetchall") },
      { cmd: "git fetch --all", cwd: path.join(lps, "consumer-many") },
      { cmd: "git fetch --all", cwd: path.join(lps, "consumer-32") },
      {
        cmd: "git fetch --all",
        cwd: path.join(lps, "consumer-many"),
        env: { CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "local-partial-source" },
      },
      { cmd: "git fetch rel", cwd: path.join(lpsConsumer, "sub", "deep") },
      { cmd: "git pull rel main", cwd: path.join(lpsConsumer, "sub", "deep") },
      { cmd: `git -C ${path.join(lpsConsumer, "sub", "deep")} fetch rel` },
      { cmd: "git fetch rel-full", cwd: path.join(lpsConsumer, "sub", "deep") },
      {
        cmd: "git fetch local",
        cwd: lpsConsumer,
        env: { CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW: "local-partial-source" },
      },
      { cmd: "git status --short" },
      { cmd: "git push origin main" },
      { cmd: "git push --force origin main" },
      { cmd: "git push -f origin main" },
      { cmd: "git push -uf origin main" },
      { cmd: "git push origin +HEAD:main" },
      { cmd: "git push origin :feature" },
      { cmd: "git push origin :feature :old" },
      { cmd: "git push origin --delete feature old" },
      { cmd: "git push --force origin :feature" },
      { cmd: "git push origin --delete feature +main" },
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
      { cmd: "git switch -f --create topic" },
      { cmd: "git switch -f --force-create topic" },
      { cmd: "git switch -f --orphan topic" },
      { cmd: "git switch -f --conflict merge main" },
      { cmd: "git checkout --conflict merge -- ." },
      { cmd: "git restore --conflict diff3 ." },
      { cmd: "git restore ." },
      { cmd: "git restore --staged ." },
      { cmd: "git restore --staged --worktree ." },
      { cmd: "git restore --pathspec-from-file paths" },
      { cmd: "env -S '-v git push --force origin main'" },
      { cmd: "sudo -u root git reset --hard" },
      { cmd: "bash -c 'git clean -fd'" },
      { cmd: "timeout 60 bash -c 'git push --force'" },
      { cmd: "bash -euo pipefail -c 'git push --force'" },
      { cmd: "stdbuf -oL git push --force" },
      { cmd: "flock -n /tmp/l -c 'git push --force'" },
      { cmd: "runuser -u bob -- git push --force" },
      { cmd: "watch -n 5 git status" },
      { cmd: "eval 'git push --force'" },
      { cmd: "CMD='git push --force'; eval \"$CMD\"" },
      { cmd: 'eval "$' + '{n}(){ :; }"' },
      { cmd: "bash <<'E'\ngit push --force\nE" },
      { cmd: "cat <<'E'\ngit push --force\nE\nbash <<'E'\ngit status\nE" },
      { cmd: "alias gp='git push --force'\ngp" },
      { cmd: "alias g=git; g push --force" },
      { cmd: "alias g=git; eval 'g push --force'" },
      { cmd: "trap 'git push --force' EXIT" },
      { cmd: "trap 'rm -f x' EXIT" },
      { cmd: "GIT=git; $GIT reset --hard origin/main" },
      { cmd: '"$(which git)" push --force' },
      { cmd: "git -c alias.fp='push --force' fp origin main" },
      { cmd: "git -c alias.nuke='!git reset --hard' nuke" },
      { cmd: "git --config-env=alias.fp=FP fp" },
      {
        cmd: "git -c alias.a1=a2 -c alias.a2=a3 -c alias.a3=status a1",
        env: { GUARDRAILS_ALIAS_DEPTH_MAX: "2" },
      },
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
        env: { CLAUDE_CODE_SESSION_ATTENDED: "1", CLAUDE_CODE_ENTRYPOINT: "cli" },
      },
      { tool: "PowerShell", cmd: "git status\rgit push --force" },
    ];

    for (const c of cases) {
      const dir = c.cwd ?? repoSha1;
      const tool = c.tool ?? "Bash";
      const { nodeRes, bashRes } = runBoth(tool, c.cmd, dir, c.env);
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
