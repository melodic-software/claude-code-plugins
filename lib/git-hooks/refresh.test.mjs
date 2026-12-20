import assert from "node:assert/strict";
import { chmodSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { describe, test } from "node:test";
import { loadPlugin, readStamp, refreshStale, repoInfo } from "./install.mjs";
import { copyState, sourceHash } from "./manifest.mjs";
import { git, here, plugin, repo, run, SKIP_NON_POSIX_OR_ROOT, WORD_CHECK } from "./test-helpers.mjs";

function setVersion(root, version) {
  const file = path.join(root, ".claude-plugin", "plugin.json");
  const data = JSON.parse(readFileSync(file, "utf8"));
  if (version === null) delete data.version;
  else data.version = version;
  writeFileSync(file, JSON.stringify(data));
}

function twoEntryPlugin(version = "1.0.0") {
  const root = plugin([
    { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false },
    { name: "second-check", event: "pre-commit", script: "second-check.sh", tools: ["grep"], rewrites: false },
  ]);
  writeFileSync(path.join(root, "git-hooks", "second-check.sh"), WORD_CHECK.replace("word-check", "second-check"));
  setVersion(root, version);
  return root;
}

function runQuietWithAutoRefresh(root, dir, enabled) {
  const prev = process.env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH;
  if (enabled === undefined) delete process.env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH;
  else process.env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH = enabled;
  try {
    return run(root, dir, "verify", "--quiet");
  } finally {
    if (prev === undefined) delete process.env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH;
    else process.env.CLAUDE_PLUGIN_OPTION_GIT_HOOKS_AUTO_REFRESH = prev;
  }
}

describe("opt-in session-start stale refresh", () => {
  test("every hook-installing plugin declares git_hooks_auto_refresh boolean default false naming shared local hooks dir", () => {
    const repoTop = path.resolve(here, "..", "..");
    const pluginsDir = path.join(repoTop, "plugins");
    const hookPlugins = readdirSync(pluginsDir)
      .filter((name) => existsSync(path.join(pluginsDir, name, "git-hooks", "entries.json")))
      .sort();
    assert.ok(hookPlugins.length >= 11);
    for (const name of hookPlugins) {
      const manifest = JSON.parse(readFileSync(path.join(pluginsDir, name, ".claude-plugin", "plugin.json"), "utf8"));
      const opt = manifest.userConfig?.git_hooks_auto_refresh;
      assert.ok(opt, `${name} must declare userConfig.git_hooks_auto_refresh`);
      assert.equal(opt.type, "boolean", `${name}: type must be boolean`);
      assert.equal(opt.default, false, `${name}: default must be false`);
      assert.match(opt.description, /shared local hooks directory.*worktree/i, `${name}: description must mention shared local hooks dir for every worktree`);
    }
  });

  test("versioned stamps record plugin version and readStamp reads both versioned and legacy stamps", () => {
    const root = twoEntryPlugin("2.1.0");
    const dir = repo();
    assert.equal(run(root, dir, "copy", "--scope", "local").code, 0);
    const copy = readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8");
    const stamp = readStamp(copy);
    assert.equal(stamp.version, "2.1.0");
    assert.equal(stamp.plugin, "demo-checks");
    assert.equal(stamp.name, "word-check");

    const legacy = `#!/bin/sh\n# demo-checks word-check sha256:${"a".repeat(64)}\necho ok\n`;
    assert.equal(readStamp(legacy).version, null);
  });

  test("default off: stale copies are never refreshed when option is unset or false", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.1.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.1\n`);

    const r = runQuietWithAutoRefresh(root, dir, undefined);
    assert.equal(r.code, 0);
    assert.equal(r.out.length, 2);
    assert.match(r.out[0], /word-check stale/);
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8")).version, "1.0.0");
  });

  test("fixture: all entries stale refreshes them, prints one summary line, and verify reports all ok", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.2.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.2\n`);

    const r = runQuietWithAutoRefresh(root, dir, "true");
    assert.equal(r.code, 0);
    assert.deepEqual(r.out, [`demo-checks: refreshed word-check, second-check in ${path.basename(dir)} (verify ok)`]);

    const after = run(root, dir, "verify");
    assert.equal(after.code, 0, after.out.join("\n"));
    assert.deepEqual(after.out, ["ok\tword-check", "ok\tsecond-check"]);
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8")).version, "1.2.0");
  });

  test("fixture: one stale and one modified entry writes nothing and leaves notice lines unchanged", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    const secondFile = path.join(dir, ".git", "hooks", "demo-checks", "second-check.sh");
    writeFileSync(secondFile, `${readFileSync(secondFile, "utf8")}# hand edit\n`);
    setVersion(root, "1.2.0");
    writeFileSync(path.join(root, "git-hooks", "word-check.sh"), `${WORD_CHECK}# updated\n`);

    const baseline = runQuietWithAutoRefresh(root, dir, "false").out;
    const withOpt = runQuietWithAutoRefresh(root, dir, "true").out;
    assert.deepEqual(withOpt, baseline);
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8")).version, "1.0.0");
  });

  test("fixture: copy stamped by a newer plugin version than the running one writes nothing", () => {
    const root = twoEntryPlugin("2.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.9.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# older\n`);

    const r = runQuietWithAutoRefresh(root, dir, "true");
    assert.equal(r.out.length, 2);
    assert.match(r.out[0], /word-check stale/);
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8")).version, "2.0.0");
  });

  test("fixture: unversioned copy stays a notice and is not refreshed", () => {
    const root = twoEntryPlugin(null);
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.1.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.1\n`);

    const r = runQuietWithAutoRefresh(root, dir, "true");
    assert.equal(r.out.length, 2);
    assert.match(r.out[0], /word-check stale/);
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8")).version, null);
  });

  test("fixture: declined entry with copy on disk keeps its decline key unchanged and writes nothing", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    run(root, dir, "decline", "--entry", "second-check");
    setVersion(root, "1.2.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.2\n`);

    const r = runQuietWithAutoRefresh(root, dir, "true");
    assert.deepEqual(r.out, ["demo-checks: git hook word-check stale; run /demo-checks:setup apply install-git-hooks"]);
    assert.equal(git(dir, ["config", "--local", "--get", "checks.demo-checks.second-check.declined"]).stdout.trim(), "true");
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "word-check.sh"), "utf8")).version, "1.0.0");
  });

  test("fixture: refresh killed after check-lib.sh is written leaves no entry modified and recovers cleanly on next session without --force", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.3.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.3\n`);

    const info = repoInfo(dir);
    const loaded = loadPlugin(root);
    assert.throws(
      () =>
        refreshStale(info, loaded, {
          onAfterLib: () => {
            throw new Error("simulated SIGKILL after check-lib.sh write");
          },
        }),
      /simulated SIGKILL/,
    );

    const midVerify = run(root, dir, "verify");
    assert.equal(midVerify.code, 1);
    assert.deepEqual(
      midVerify.out.map((line) => line.split("\t")[0]),
      ["stale", "stale"],
      "interrupted refresh reads no entry as modified",
    );

    const recovered = runQuietWithAutoRefresh(root, dir, "true");
    assert.deepEqual(recovered.out, [`demo-checks: refreshed word-check, second-check in ${path.basename(dir)} (verify ok)`]);
    assert.equal(run(root, dir, "verify").code, 0);
  });

  test("fixture: refresh interrupted after first entry completes resumes remaining stale entries cleanly on retry", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.3.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.3\n`);

    const info = repoInfo(dir);
    const loaded = loadPlugin(root);
    let libWrites = 0;
    assert.throws(
      () =>
        refreshStale(info, loaded, {
          onAfterLib: () => {
            libWrites += 1;
            if (libWrites === 2) throw new Error("simulated SIGKILL before second entry");
          },
        }),
      /simulated SIGKILL before second entry/,
    );

    const midVerify = run(root, dir, "verify");
    assert.equal(midVerify.code, 1);
    assert.deepEqual(
      midVerify.out.map((line) => line.split("\t")[0]),
      ["ok", "stale"],
      "first entry completed at new version while second entry stays stale",
    );

    const resumed = refreshStale(repoInfo(dir), loadPlugin(root));
    assert.equal(resumed.refreshed, true);
    assert.deepEqual(resumed.entries, ["second-check"]);
    assert.deepEqual(resumed.remaining, []);
    assert.equal(existsSync(path.join(dir, ".git", "hooks", "demo-checks", ".refresh-backup-check-lib.sh")), false);
    assert.equal(existsSync(path.join(dir, ".git", "hooks", "demo-checks", ".refresh-backup")), false);
    assert.equal(run(root, dir, "verify").code, 0);
    assert.equal(readStamp(readFileSync(path.join(dir, ".git", "hooks", "demo-checks", "second-check.sh"), "utf8")).version, "1.3.0");
  });

  test("fixture: refresh changing shared assets interrupted after first entry keeps second entry stale and recovers cleanly on retry", () => {
    const sharedAssets = ["lib/resolve-tool.sh", "git-hooks/adapters.sh"];
    const root = plugin([
      { name: "format", event: "pre-commit", script: "format.sh", tools: ["grep"], rewrites: false, assets: sharedAssets },
      { name: "lint", event: "pre-commit", script: "lint.sh", tools: ["grep"], rewrites: false, assets: sharedAssets },
    ]);
    writeFileSync(path.join(root, "git-hooks", "format.sh"), WORD_CHECK.replace("word-check", "format"));
    writeFileSync(path.join(root, "git-hooks", "lint.sh"), WORD_CHECK.replace("word-check", "lint"));
    mkdirSync(path.join(root, "lib"), { recursive: true });
    writeFileSync(path.join(root, "lib", "resolve-tool.sh"), "#!/bin/sh\n# resolve-tool v1.0.0\n");
    writeFileSync(path.join(root, "git-hooks", "adapters.sh"), "# adapters v1.0.0\n");
    setVersion(root, "1.0.0");

    const dir = repo();
    assert.equal(run(root, dir, "copy", "--scope", "local").code, 0);

    setVersion(root, "1.1.0");
    writeFileSync(path.join(root, "lib", "resolve-tool.sh"), "#!/bin/sh\n# resolve-tool v1.1.0\n");
    writeFileSync(path.join(root, "git-hooks", "adapters.sh"), "# adapters v1.1.0\n");

    const info = repoInfo(dir);
    const loaded = loadPlugin(root);
    let libWrites = 0;
    assert.throws(
      () =>
        refreshStale(info, loaded, {
          onAfterLib: () => {
            libWrites += 1;
            if (libWrites === 2) throw new Error("simulated SIGKILL after entry 1 updated shared assets");
          },
        }),
      /simulated SIGKILL after entry 1 updated shared assets/,
    );

    const installedDir = path.join(dir, ".git", "hooks", "demo-checks");
    const backupDir = path.join(installedDir, ".refresh-backup");
    assert.equal(readFileSync(path.join(installedDir, "resolve-tool.sh"), "utf8"), "#!/bin/sh\n# resolve-tool v1.1.0\n");
    assert.equal(readFileSync(path.join(backupDir, "resolve-tool.sh"), "utf8"), "#!/bin/sh\n# resolve-tool v1.0.0\n");
    assert.equal(readFileSync(path.join(backupDir, "adapters.sh"), "utf8"), "# adapters v1.0.0\n");

    const formatEntry = loaded.entries[0];
    const lintEntry = loaded.entries[1];
    assert.equal(copyState(path.join(installedDir, formatEntry.script), formatEntry, sourceHash(loaded, formatEntry)), "ok");
    assert.equal(
      copyState(path.join(installedDir, lintEntry.script), lintEntry, sourceHash(loaded, lintEntry)),
      "stale",
      "second entry sharing overwritten assets must stay stale, not modified",
    );

    const midVerify = run(root, dir, "verify");
    assert.equal(midVerify.code, 1);
    assert.deepEqual(
      midVerify.out.map((line) => line.split("\t")[0]),
      ["ok", "stale"],
    );

    const resumed = refreshStale(repoInfo(dir), loadPlugin(root));
    assert.equal(resumed.refreshed, true);
    assert.deepEqual(resumed.entries, ["lint"]);
    assert.deepEqual(resumed.remaining, []);
    assert.equal(existsSync(backupDir), false, "backup directory removed once refresh completes");
    assert.equal(run(root, dir, "verify").code, 0);
    assert.equal(readStamp(readFileSync(path.join(installedDir, "lint.sh"), "utf8")).version, "1.1.0");
  });

  test("fixture: interrupted shared-asset refresh does not overwrite backup on second failure and still detects genuine script edits", () => {
    const sharedAssets = ["lib/resolve-tool.sh"];
    const root = plugin([
      { name: "format", event: "pre-commit", script: "format.sh", tools: ["grep"], rewrites: false, assets: sharedAssets },
      { name: "lint", event: "pre-commit", script: "lint.sh", tools: ["grep"], rewrites: false, assets: sharedAssets },
    ]);
    writeFileSync(path.join(root, "git-hooks", "format.sh"), WORD_CHECK.replace("word-check", "format"));
    writeFileSync(path.join(root, "git-hooks", "lint.sh"), WORD_CHECK.replace("word-check", "lint"));
    mkdirSync(path.join(root, "lib"), { recursive: true });
    writeFileSync(path.join(root, "lib", "resolve-tool.sh"), "#!/bin/sh\n# resolve-tool v1.0.0\n");
    setVersion(root, "1.0.0");

    const dir = repo();
    assert.equal(run(root, dir, "copy", "--scope", "local").code, 0);

    setVersion(root, "1.1.0");
    writeFileSync(path.join(root, "lib", "resolve-tool.sh"), "#!/bin/sh\n# resolve-tool v1.1.0\n");

    const loaded = loadPlugin(root);
    let libWrites = 0;
    assert.throws(
      () =>
        refreshStale(repoInfo(dir), loaded, {
          onAfterLib: () => {
            libWrites += 1;
            if (libWrites === 2) throw new Error("first crash");
          },
        }),
      /first crash/,
    );
    assert.throws(
      () =>
        refreshStale(repoInfo(dir), loaded, {
          onAfterLib: () => {
            throw new Error("second crash before lint completes");
          },
        }),
      /second crash/,
    );

    const installedDir = path.join(dir, ".git", "hooks", "demo-checks");
    assert.equal(
      readFileSync(path.join(installedDir, ".refresh-backup", "resolve-tool.sh"), "utf8"),
      "#!/bin/sh\n# resolve-tool v1.0.0\n",
      "retry must keep original v1.0.0 backup intact",
    );

    const lintFile = path.join(installedDir, "lint.sh");
    writeFileSync(lintFile, `${readFileSync(lintFile, "utf8")}# genuine user edit\n`);
    assert.equal(copyState(lintFile, loaded.entries[1], sourceHash(loaded, loaded.entries[1])), "modified");
  });

  test("local scope only: shared copies under .githooks are never rewritten by auto-refresh", () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "shared");
    git(dir, ["config", "core.hooksPath", ".githooks"]);
    setVersion(root, "1.2.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.2\n`);

    const r = runQuietWithAutoRefresh(root, dir, "true");
    assert.equal(r.out.length, 2);
    assert.match(r.out[0], /word-check stale/);
    assert.equal(readStamp(readFileSync(path.join(dir, ".githooks", "demo-checks", "word-check.sh"), "utf8")).version, "1.0.0");
  });

  test("quiet auto-refresh falls back to read-only drift lines with exit 0 on EACCES", SKIP_NON_POSIX_OR_ROOT, () => {
    const root = twoEntryPlugin("1.0.0");
    const dir = repo();
    run(root, dir, "copy", "--scope", "local");
    setVersion(root, "1.2.0");
    writeFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), `${readFileSync(path.join(root, "lib", "git-hooks", "check-lib.sh"), "utf8")}# v1.2\n`);

    const pluginHooksDir = path.join(dir, ".git", "hooks", "demo-checks");
    chmodSync(pluginHooksDir, 0o555);
    try {
      const r = runQuietWithAutoRefresh(root, dir, "true");
      assert.equal(r.code, 0);
      assert.equal(r.out.length, 2);
      assert.match(r.out[0], /word-check stale/);
      assert.equal(existsSync(path.join(dir, ".git", "hooks", ".plugin-refresh.lock")), false, "lock released after EACCES");
    } finally {
      chmodSync(pluginHooksDir, 0o755);
    }
  });
});
