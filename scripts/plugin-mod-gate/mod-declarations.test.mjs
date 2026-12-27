import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import { declarationFailures, readPluginTree } from "./mod-declarations.mjs";
import { loadPolicy } from "./mod-policy.mjs";

const policyFile = fileURLToPath(new URL("./mod-policy.json", import.meta.url));
const cli = fileURLToPath(new URL("./check-mod-declarations.mjs", import.meta.url));

const scratch = mkdtempSync(join(tmpdir(), "mod-declarations-"));
after(() => rmSync(scratch, { recursive: true, force: true }));

const policy = {
  ...loadPolicy(policyFile),
  guardPlugins: ["guardrails"],
  mods: {},
};
const MODULE = { modules: ["./register.ts"] };
const GUARD_HOOK = { hooks: { PreToolUse: [{ hooks: [] }] } };

let trees = 0;
function treeOf(plugins) {
  trees += 1;
  const root = join(scratch, String(trees));
  for (const [plugin, files] of Object.entries({ guardrails: {}, ...plugins })) {
    mkdirSync(join(root, plugin), { recursive: true });
    for (const [file, content] of Object.entries(files)) {
      const target = join(root, plugin, file);
      mkdirSync(dirname(target), { recursive: true });
      writeFileSync(target, typeof content === "string" ? content : JSON.stringify(content));
    }
  }
  return root;
}

const failuresOf = (plugins, overrides = {}) =>
  declarationFailures(readPluginTree(treeOf(plugins)), { ...policy, ...overrides });

const approval = (settingsGuards = []) => ({
  mods: { ui: { calls: [], hooks: [], settingsGuards, reason: "test" } },
});

describe("guard plugins", () => {
  const manifest = ".claude-plugin/plugin.json";
  const forbidden = {
    "hooks/hooks.json": { "hooks/hooks.json": MODULE },
    "an inline plugin.json object": { [manifest]: { hooks: { modules: ["./hooks/register.ts"] } } },
    "an inline object in a plugin.json list": { [manifest]: { hooks: [MODULE] } },
    "a hooks file plugin.json names": {
      [manifest]: { hooks: "./hooks/extra.json" },
      "hooks/extra.json": MODULE,
    },
    "a hooks file plugin.json names through the plugin root": {
      [manifest]: { hooks: [`\${CLAUDE_PLUGIN_ROOT}/hooks/extra.json`] },
      "hooks/extra.json": MODULE,
    },
  };
  for (const [label, files] of Object.entries(forbidden)) {
    it(`fails guardrails declaring modules in ${label}`, () => {
      const failures = failuresOf({ guardrails: files });
      assert.equal(failures.length, 1);
      assert.match(failures[0], /guardrails: a guard plugin may not declare `modules`.*remove/);
    });
  }

  it("passes guardrails with settings hooks only", () => {
    assert.deepEqual(failuresOf({ guardrails: { "hooks/hooks.json": GUARD_HOOK } }), []);
  });

  it("fails when a listed guard plugin no longer exists", () => {
    const failures = failuresOf({}, { guardPlugins: ["guardrails", "renamed"] });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /renamed: stale guardPlugins entry/);
  });
});

describe("mods beside settings guards", () => {
  const both = { "hooks/hooks.json": { ...MODULE, ...GUARD_HOOK } };

  it("fails a mod beside an unreviewed PreToolUse settings hook", () => {
    const failures = failuresOf({ ui: both });
    assert.equal(failures.length, 1);
    assert.match(failures[0], /add "PreToolUse" to mods\.ui\.settingsGuards/);
  });
  it("passes it once reviewed", () => {
    assert.deepEqual(failuresOf({ ui: both }, approval(["PreToolUse"])), []);
  });
  it("fails a settings-guard approval with no hook left", () => {
    const failures = failuresOf({ ui: { "hooks/hooks.json": MODULE } }, approval(["PreToolUse"]));
    assert.equal(failures.length, 1);
    assert.match(failures[0], /stale approval/);
  });
});

describe("declarations", () => {
  it("fails an approval for a plugin that ships no mod", () => {
    const failures = failuresOf({ ui: { "hooks/hooks.json": GUARD_HOOK } }, approval());
    assert.equal(failures.length, 1);
    assert.match(failures[0], /ui: stale approval: the plugin declares no mod/);
  });

  for (const [label, content] of Object.entries({
    "that is not JSON": "{",
    "whose modules is a string": { modules: "./register.ts" },
  })) {
    it(`fails a hooks file ${label}`, () => {
      assert.equal(failuresOf({ ui: { "hooks/hooks.json": content } }).length, 1);
    });
  }

  it("resolves module paths from the file that declares them", () => {
    const tree = readPluginTree(treeOf({ ui: { "hooks/hooks.json": MODULE } }));
    assert.deepEqual(tree.get("ui").modules, [
      { file: "hooks/hooks.json", path: "hooks/register.ts" },
    ]);
  });
});

describe("check-mod-declarations.mjs", () => {
  const run = (...args) => spawnSync(process.execPath, [cli, ...args], { encoding: "utf8" });

  it("exits 1 on a violation and still lists the mods", () => {
    const { status, stdout, stderr } = run(
      treeOf({ guardrails: { "hooks/hooks.json": MODULE } }),
      policyFile,
    );
    assert.equal(status, 1);
    assert.equal(stdout, "guardrails\n");
    assert.match(stderr, /guardrails: a guard plugin may not declare/);
  });

  it("exits 2 when the policy cannot be read", () => {
    const root = treeOf({});
    assert.equal(run(root, join(root, "missing.json")).status, 2);
  });
});
