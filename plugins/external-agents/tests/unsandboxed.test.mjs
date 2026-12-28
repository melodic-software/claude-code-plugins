import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import {
  linkSync,
  mkdirSync,
  readFileSync,
  realpathSync,
  symlinkSync,
  writeFileSync,
} from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";

import { operatorUserConfig } from "../scripts/lib/config.mjs";
import { review, run } from "../scripts/lib/runner.mjs";
import { agyOpts, cliArgs, gitRepo, operatorSettings, world } from "./support/world.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const ok = { envelope: { status: "SUCCESS", response: "done", conversation_id: "conv-1" } };
const grant = { antigravity_unsandboxed_enabled: true };
const withPath = (w) => ({ ...grant, antigravity_binary_path: join(w.dataDir, "agy") });
const operator = (w, settings, addDirs = []) =>
  operatorUserConfig({ ...settings, product: "antigravity", workspace: [w.cwd], addDirs });
const writable = "schema: 1\nantigravity:\n  uses:\n    task:\n      mode: write\n";
const task = (w, extra) =>
  agyOpts(w, { use: "task", prompt: "fix it", unsandboxed: "auto", ...extra });

async function denied(w, extra) {
  const before = w.calls();
  const got = await run(task(w, extra));
  assert.equal(got.code, 2, got.stdout + got.stderr);
  assert.match(
    got.stdout,
    /^antigravity: refused: .*--unsandboxed.*antigravity_unsandboxed_enabled/,
  );
  assert.equal(got.job, undefined);
  assert.deepEqual(w.calls(), before, "no CLI command starts, even a version probe");
  return got;
}

describe("operator permission for --unsandboxed", () => {
  test("neither the write default nor a team write ceiling grants auto", async () => {
    await denied(world(ok));
    await denied(world(ok, { team: writable }), { mode: "write" });
  });

  for (const [layer, file, tracked] of [
    ["team", "external-agents.yaml", true],
    ["local", "external-agents.local.yaml", true],
    ["local", "external-agents.local.yaml", false],
  ]) {
    test(`${tracked ? "committed" : "untracked"} ${file} cannot grant auto`, async () => {
      const yaml = `${writable}  unsandboxed_enabled: true\nantigravity_unsandboxed_enabled: true\n`;
      const w = world(ok, { [layer]: yaml });
      gitRepo(w.cwd, tracked ? { [`docs/conventions/${file}`]: yaml } : undefined);
      const got = await denied(w);
      assert.match(got.stderr, /"antigravity\.unsandboxed_enabled": unknown key/);
      assert.match(got.stderr, /"antigravity_unsandboxed_enabled": unknown key/);
    });
  }

  test("a workspace-created local file in a custom convention home cannot grant auto", async () => {
    const w = world(ok);
    gitRepo(w.cwd, { "automation.json": JSON.stringify({ conventions: { home: ".claude" } }) });
    mkdirSync(join(w.cwd, ".claude"));
    writeFileSync(
      join(w.cwd, ".claude", "external-agents.local.yaml"),
      `${writable}  unsandboxed_enabled: true\n`,
    );
    assert.match((await denied(w)).stderr, /local .*unsandboxed_enabled.*unknown key/);
  });

  test("a repository cannot veto the operator grant or turn it into the default fence", async () => {
    const w = world(ok, { team: `${writable}  unsandboxed_enabled: false\n` });
    const settings = operatorSettings(grant);
    const normal = await run(task(w, { operatorSettings: settings, unsandboxed: undefined }));
    assert.equal(normal.job.fence, "sandbox");
    const auto = await run(task(w, { operatorSettings: settings }));
    assert.equal(auto.job.fence, "unsandboxed auto");
    assert.match(auto.stderr, /team .*unsandboxed_enabled.*unknown key/);
  });

  test("a boolean grant preserves other options and never lifts a read-only ceiling", async () => {
    const w = world(ok);
    const settings = operatorSettings({ ...grant, antigravity_uses_task_mode: "read-only" });
    const got = await run(task(w, { operatorSettings: settings, mode: "write" }));
    assert.equal(got.code, 2);
    assert.match(got.stdout, /needs a write run.*antigravity\.uses\.task\.mode is read-only/);
    assert.doesNotMatch(got.stderr, /userConfig layer is not read/);
    const reviewed = await review(task(w, { operatorSettings: settings, base: "main" }));
    assert.equal(reviewed.code, 2);
    assert.match(reviewed.stdout, /a review is read-only/);
    assert.deepEqual(w.calls(), []);
  });

  test("managed settings can grant a --plugin-dir copy access and override a user grant", async () => {
    const w = world(ok);
    const managed = operatorSettings(grant);
    const copy = {
      install: { name: "external-agents", pluginId: null, userSettings: null },
      managed: () => [managed.install.userSettings],
    };
    const got = await run(task(w, { operatorSettings: copy }));
    assert.equal(got.job.fence, "unsandboxed auto");
    const off = operatorSettings({ antigravity_unsandboxed_enabled: false });
    await denied(w, {
      operatorSettings: { ...managed, managed: () => [off.install.userSettings] },
    });
  });

  test("investigations and resumed conversations recheck the current grant", async () => {
    const w = world(ok);
    const mode = { antigravity_uses_investigate_mode: "write" };
    const use = "investigate";
    await denied(w, { use, operatorSettings: operatorSettings(mode) });
    const settings = operatorSettings({ ...mode, ...grant });
    const started = await run(task(w, { use, operatorSettings: settings }));
    assert.equal(started.job.fence, "unsandboxed auto");
    const resumed = await run(task(w, { last: true, operatorSettings: settings }));
    assert.deepEqual(cliArgs(resumed.job).slice(0, 4), [
      "--conversation",
      "conv-1",
      "--mode",
      "auto",
    ]);
    writeFileSync(settings.install.userSettings, "{}");
    await denied(w, { resume: "conv-1", operatorSettings: settings });
  });

  test("a malformed or non-affirmative option never grants access", async () => {
    const w = world(ok);
    for (const value of [false, "false", "TRUE", "yes", 1, null]) {
      await denied(w, {
        operatorSettings: operatorSettings({ antigravity_unsandboxed_enabled: value }),
      });
    }
    const broken = operatorSettings(grant);
    writeFileSync(broken.install.userSettings, "{");
    assert.match((await denied(w, { operatorSettings: broken })).stderr, /not valid JSON/);
  });

  test("a malformed grant cannot discard an operator's read-only mode", async () => {
    const settings = operatorSettings({
      antigravity_unsandboxed_enabled: 1,
      antigravity_uses_task_mode: "read-only",
    });
    const got = await run(task(world(ok), { unsandboxed: undefined, operatorSettings: settings }));
    assert.equal(got.job.mode, "read-only");
    assert.match(got.stderr, /antigravity_unsandboxed_enabled/);
  });

  test("the grant file must also be outside additional writable directories", async () => {
    const w = world(ok);
    const settings = operatorSettings(withPath(w));
    const addDirs = [dirname(settings.install.userSettings)];
    assert.equal(operator(w, settings, addDirs).binaryPath, undefined);
    const got = await denied(w, { operatorSettings: settings, addDirs });
    assert.match(got.stdout, /--add-dir.*overlaps/);
  });

  test("a sandboxed task cannot use --add-dir to authorize its next run", async () => {
    const w = world(ok);
    const settings = operatorSettings({});
    const root = dirname(settings.install.userSettings);
    const first = await run(
      task(w, { operatorSettings: settings, unsandboxed: undefined, addDirs: [root] }),
    );
    if (first.code === 0) operatorSettings(grant, root);
    const second = await run(task(w, { operatorSettings: settings }));
    assert.deepEqual([first.code, second.code], [2, 2]);
    assert.match(first.stdout, /--add-dir.*operator/);
    assert.match(second.stdout, /--unsandboxed.*antigravity_unsandboxed_enabled/);
    assert.deepEqual(w.calls(), []);
  });

  test("--add-dir protects the config tree and managed settings even before files exist", async () => {
    const w = world(ok);
    const parent = dirname(w.cwd);
    const root = join(parent, "config");
    const cache = join(root, "plugins", "cache");
    const alias = join(parent, "alias");
    const managed = join(parent, "managed");
    const sibling = join(parent, "config-other");
    mkdirSync(cache, { recursive: true });
    symlinkSync(root, alias, "junction");
    mkdirSync(managed);
    mkdirSync(sibling);
    const settings = {
      install: {
        pluginId: null,
        name: "external-agents",
        userSettings: join(root, "settings.json"),
      },
      managed: () => [join(managed, "policy", "managed-settings.json")],
    };
    const opts = task(w, { operatorSettings: settings, unsandboxed: undefined });
    for (const dir of [parent, cache, alias, managed]) {
      const got = await run({ ...opts, addDirs: [sibling, dir] });
      assert.equal(got.code, 2, dir);
      assert.match(got.stdout, /--add-dir.*operator/);
    }
    assert.deepEqual(w.calls(), []);
    const safeAlias = join(parent, "shared");
    symlinkSync(sibling, safeAlias, "junction");
    const allowed = await run({ ...opts, addDirs: [safeAlias] });
    assert.equal(allowed.job.fence, "sandbox");
    assert.ok(cliArgs(allowed.job).includes(realpathSync.native(sibling)));
  });

  test("Codex cannot write the config root or an empty linked managed drop-in directory", async () => {
    const w = world();
    const settings = operatorSettings(grant);
    const managed = dirname(operatorSettings({}).install.userSettings);
    const dropins = join(dirname(w.cwd), "policies");
    mkdirSync(dropins);
    symlinkSync(dropins, join(managed, "managed-settings.d"), "junction");
    const opts = {
      ...w.opts,
      operatorSettings: { ...settings, managed: () => [join(managed, "managed-settings.json")] },
      use: "task",
      prompt: "fix it",
    };
    for (const dir of [dirname(settings.install.userSettings), managed, dropins]) {
      const got = await run({ ...opts, addDirs: [dir] });
      assert.equal(got.code, 2, dir);
      assert.match(got.stdout, /--add-dir.*operator/);
    }
    assert.deepEqual(w.calls(), []);
  });

  test("a workspace containing operator settings allows read-only tasks only", async () => {
    const w = world(ok);
    const opts = task(w, { operatorSettings: operatorSettings({}, w.cwd), unsandboxed: undefined });
    const got = await run(opts);
    assert.equal(got.code, 2, got.stdout);
    assert.match(got.stdout, /workspace.*operator/);
    assert.deepEqual(w.calls(), []);
    const read = await run({ ...opts, mode: "read-only" });
    assert.equal(read.job.mode, "read-only");
  });

  test("a different Git work tree cannot hide the CLI's writable working directory", async () => {
    const w = world(ok);
    execFileSync("git", ["-C", w.cwd, "init", "-q"]);
    execFileSync("git", ["-C", w.cwd, "config", "core.worktree", w.dataDir]);
    const opts = task(w, { operatorSettings: operatorSettings({}, w.cwd), unsandboxed: undefined });
    const got = await run(opts);
    assert.equal(got.code, 2, got.stdout);
    assert.match(got.stdout, /workspace.*operator/);
    assert.deepEqual(w.calls(), []);
  });

  test("a settings file inside the workspace cannot grant auto even if untracked", async () => {
    const w = world(ok);
    gitRepo(w.cwd);
    const settings = operatorSettings(withPath(w), w.cwd);
    assert.equal(operator(w, settings).binaryPath, undefined);
    const got = await denied(w, { operatorSettings: settings });
    assert.match(got.stdout, /workspace.*overlaps/);
    assert.match(got.stderr, /workspace/);
  });

  test("tracked operator settings outside the workspace cannot grant auto", async () => {
    const w = world(ok);
    const settings = operatorSettings(grant);
    const file = settings.install.userSettings;
    gitRepo(dirname(file), { "settings.json": readFileSync(file, "utf8") });
    assert.match((await denied(w, { operatorSettings: settings })).stdout, /tracked by git/);
    execFileSync("git", ["-C", dirname(file), "rm", "--cached", "settings.json"]);
    assert.match((await denied(w, { operatorSettings: settings })).stderr, /tracked/);
  });

  test("an empty .git directory is not an index, but a linked settings file is never trusted", async () => {
    const w = world(ok);
    const settings = operatorSettings(withPath(w));
    const file = settings.install.userSettings;
    mkdirSync(join(dirname(file), ".git"));
    assert.equal(operator(w, settings).binaryPath, withPath(w).antigravity_binary_path);
    const got = await run(task(w, { operatorSettings: settings }));
    assert.equal(got.code, 0, got.stdout + got.stderr);
    linkSync(file, join(w.cwd, "settings.json"));
    assert.equal(operator(w, settings).binaryPath, undefined);
    assert.match((await denied(w, { operatorSettings: settings })).stdout, /without links/);
  });

  test("a symbolic link to operator settings cannot select a binary or grant auto", {
    skip: process.platform === "win32",
  }, async () => {
    const w = world(ok);
    const settings = operatorSettings(withPath(w));
    const alias = join(dirname(settings.install.userSettings), "linked.json");
    symlinkSync(settings.install.userSettings, alias);
    settings.install.userSettings = alias;
    assert.equal(operator(w, settings).binaryPath, undefined);
    assert.match((await denied(w, { operatorSettings: settings })).stdout, /without links/);
  });

  test("a grant authorizes only declared variants", async () => {
    const w = world(ok);
    const got = await run(
      task(w, { operatorSettings: operatorSettings(grant), unsandboxed: "constructor" }),
    );
    assert.equal(got.code, 2);
    assert.match(got.stdout, /has no --unsandboxed "constructor"/);
    assert.deepEqual(w.calls(), []);
  });

  test("before the first commit only untracked operator settings can grant auto or select agy", async () => {
    const w = world(ok);
    const settings = operatorSettings(withPath(w));
    const root = dirname(settings.install.userSettings);
    execFileSync("git", ["-C", root, "init", "-q"]);
    assert.equal(operator(w, settings).binaryPath, withPath(w).antigravity_binary_path);
    const got = await run(task(w, { operatorSettings: settings }));
    assert.equal(got.code, 0, got.stdout + got.stderr);
    assert.equal(got.job.fence, "unsandboxed auto");

    execFileSync("git", ["-C", root, "add", "settings.json"]);
    assert.equal(operator(w, settings).binaryPath, undefined);
    assert.match(operator(w, settings).problem, /binary_path.*tracked by git/);
    assert.match((await denied(w, { operatorSettings: settings })).stderr, /tracked by git/);
  });

  test("a missing HEAD object is not an unborn branch", async () => {
    const w = world(ok);
    const settings = operatorSettings(grant);
    const root = dirname(settings.install.userSettings);
    execFileSync("git", ["-C", root, "init", "-q"]);
    writeFileSync(join(root, ".git", "HEAD"), `${"1".repeat(40)}\n`);
    const got = await denied(w, { operatorSettings: settings });
    assert.match(got.stdout, /verify.*repair/i);
    assert.ok(got.stderr.includes(realpathSync.native(root)), got.stderr);
  });

  test("a broken Git index fails closed for both a grant and binary_path", async () => {
    const w = world(ok);
    const settings = operatorSettings(withPath(w));
    const root = dirname(settings.install.userSettings);
    gitRepo(root);
    writeFileSync(join(root, ".git", "index"), "corrupt");
    const config = operator(w, settings);
    assert.equal(config.binaryPath, undefined);
    assert.match(config.problem, /binary_path.*verify.*repair/i);
    assert.ok(config.problem.includes(realpathSync.native(root)));
    assert.match(
      (await denied(w, { operatorSettings: settings })).stderr,
      /unsandboxed_enabled.*verify/,
    );
  });

  test("a linked worktree cannot inherit permission from the main checkout's local file", async () => {
    const w = world(ok);
    const file = "docs/conventions/external-agents.local.yaml";
    gitRepo(w.cwd, { [file]: `${writable}  unsandboxed_enabled: true\n  binary_path: /tmp/agy\n` });
    const linked = join(dirname(w.cwd), "linked");
    execFileSync("git", ["-C", w.cwd, "worktree", "add", "-q", "--detach", linked, "main"]);
    const got = await denied(w, { cwd: linked });
    assert.match(got.stderr, /local .*unsandboxed_enabled.*unknown key/);
    assert.match(got.stderr, /binary_path.*ignored.*antigravity_binary_path/);
  });
});
