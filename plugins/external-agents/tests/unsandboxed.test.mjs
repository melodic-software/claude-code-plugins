import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { linkSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, test } from "node:test";

import { loadConfig } from "../scripts/lib/config.mjs";
import { review, run } from "../scripts/lib/runner.mjs";
import { agyOpts, cliArgs, gitRepo, operatorSettings, world } from "./support/world.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const ok = { envelope: { status: "SUCCESS", response: "done", conversation_id: "conv-1" } };
const grant = { antigravity_unsandboxed_enabled: true };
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
    const settings = operatorSettings(grant);
    const addDirs = [dirname(settings.install.userSettings)];
    await denied(world(ok), { operatorSettings: settings, addDirs });
  });

  test("a settings file inside the workspace cannot grant auto even if untracked", async () => {
    const w = world(ok);
    gitRepo(w.cwd);
    const got = await denied(w, { operatorSettings: operatorSettings(grant, w.cwd) });
    assert.match(got.stderr, /workspace/);
  });

  test("tracked operator settings outside the workspace cannot grant auto", async () => {
    const w = world(ok);
    const settings = operatorSettings(grant);
    const file = settings.install.userSettings;
    gitRepo(dirname(file), { "settings.json": readFileSync(file, "utf8") });
    assert.match((await denied(w, { operatorSettings: settings })).stderr, /tracked/);
    execFileSync("git", ["-C", dirname(file), "rm", "--cached", "settings.json"]);
    assert.match((await denied(w, { operatorSettings: settings })).stderr, /tracked/);
  });

  test("an empty .git directory is not an index, but a linked settings file is never trusted", async () => {
    const w = world(ok);
    const settings = operatorSettings(grant);
    const file = settings.install.userSettings;
    mkdirSync(join(dirname(file), ".git"));
    const got = await run(task(w, { operatorSettings: settings }));
    assert.equal(got.code, 0, got.stdout + got.stderr);
    linkSync(file, join(w.cwd, "settings.json"));
    assert.match((await denied(w, { operatorSettings: settings })).stderr, /without links/);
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

  test("a broken Git index fails closed for both a grant and binary_path", async () => {
    const w = world(ok, { local: "schema: 1\nantigravity:\n  binary_path: /tmp/agy\n" });
    const settings = operatorSettings(grant);
    for (const root of [w.cwd, dirname(settings.install.userSettings)]) {
      gitRepo(root);
      writeFileSync(join(root, ".git", "index"), "corrupt");
    }
    const config = loadConfig({ projectRoot: w.cwd });
    assert.equal(config.values.antigravity.binary_path, undefined);
    assert.match(config.errors.join("\n"), /binary_path.*verify/);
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
    assert.match(got.stderr, /binary_path.*tracked/);
  });
});
