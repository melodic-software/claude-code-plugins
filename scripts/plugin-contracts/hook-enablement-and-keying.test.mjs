// test-scope: scripts/plugin-contracts/hook-enablement-and-keying.mjs scripts/plugin-contracts/context.mjs scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/manifest-files.ts scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, sep } from "node:path";
import { describe, it } from "node:test";

import { checkHookEnablementAndKeying, hasNonExemptHooks } from "./hook-enablement-and-keying.mjs";

function makeContext(files, root = "/repo") {
  const pluginRoot = `${root}/plugins`;
  const map = new Map();
  for (const [rel, content] of Object.entries(files)) {
    map.set(`${root}/${rel}`, content);
  }
  const pluginFiles = [...map.keys()];
  const pluginFileSet = new Set(pluginFiles);
  return {
    root,
    pluginRoot,
    pluginFiles,
    pluginFileSet,
    pluginManifests: pluginFiles.filter((p) => p.endsWith("/.claude-plugin/plugin.json")),
    pluginPathParts: (p) => p.slice(pluginRoot.length + 1).split(sep),
    read: (p) => map.get(p) ?? readFileSync(p, "utf8"),
    formatPath: (p, message) => `${p.slice(root.length + 1)}: ${message}`,
  };
}

const PLUGIN_ROOT_TOKEN = "$" + "{CLAUDE_PLUGIN_ROOT}";
const hooksConfig = (event, handler) => ({
  hooks: { [event]: [{ hooks: [{ type: "command", ...handler }] }] },
});
const SIMPLE_HOOK = JSON.stringify(hooksConfig("SessionStart", { command: "bash x.sh" }));

function assertFailure(failures, path, text) {
  assert.ok(
    failures.some((m) => m.includes(path) && m.includes(text)),
    failures.join("\n"),
  );
}

describe("hasNonExemptHooks", () => {
  it("recognizes exempt subagent-confining gates in exec and shell forms", () => {
    const exemptExec = hooksConfig("PreToolUse", {
      command: "node",
      args: [`${PLUGIN_ROOT_TOKEN}/hooks/drift-checker-fetch-gate.mjs`],
    });
    const exemptShell = hooksConfig("PreToolUse", {
      command: `printf %s "$p" | exec node "${PLUGIN_ROOT_TOKEN}/lib/docs-fetcher-gate.mjs" discovery:docs-fetcher`,
    });
    assert.equal(hasNonExemptHooks("multi-agent", exemptExec), false);
    assert.equal(hasNonExemptHooks("discovery", exemptShell), false);
    assert.equal(hasNonExemptHooks("other", exemptExec), true);
    assert.equal(hasNonExemptHooks("moddy", { modules: ["./register.tsx"] }), true);
  });
});

describe("checkHookEnablementAndKeying", () => {
  it("enforces boolean *_enabled userConfig options for plugins with non-exempt hooks", () => {
    const ctx = makeContext({
      "plugins/good/.claude-plugin/plugin.json": JSON.stringify({
        name: "good",
        userConfig: { good_enabled: { type: "boolean", default: true } },
      }),
      "plugins/good/skills/x/fixtures/.claude-plugin/plugin.json": JSON.stringify({
        name: "fixture-only",
      }),
      "plugins/good/hooks/hooks.json": SIMPLE_HOOK,
      "plugins/missing/.claude-plugin/plugin.json": JSON.stringify({
        name: "missing",
        userConfig: {},
      }),
      "plugins/missing/hooks/hooks.json": SIMPLE_HOOK,
      "plugins/wrongtype/.claude-plugin/plugin.json": JSON.stringify({
        name: "wrongtype",
        userConfig: { wrongtype_enabled: { type: "string", default: "true" } },
      }),
      "plugins/wrongtype/hooks/hooks.json": SIMPLE_HOOK,
      "plugins/baddefault/.claude-plugin/plugin.json": JSON.stringify({
        name: "baddefault",
        userConfig: { baddefault_enabled: { type: "boolean", default: "yes" } },
      }),
    });

    const res = checkHookEnablementAndKeying(ctx);
    assert.ok(!res.failures.some((m) => m.includes("plugins/good/")));
    assertFailure(
      res.failures,
      "plugins/missing/hooks/hooks.json",
      "no boolean *_enabled option",
    );
    assertFailure(
      res.failures,
      "plugins/wrongtype/.claude-plugin/plugin.json",
      'must declare type: "boolean"',
    );
    assertFailure(
      res.failures,
      "plugins/baddefault/.claude-plugin/plugin.json",
      "default must be a boolean",
    );
  });

  it(`requires plugins referencing ${PLUGIN_ROOT_TOKEN}/lib/state-key.sh to ship the helper`, () => {
    const ctx = makeContext({
      "plugins/keyed/skills/run/SKILL.md": `bash "${PLUGIN_ROOT_TOKEN}/lib/state-key.sh"\n`,
      "plugins/keyed/lib/state-key.sh": "#!/usr/bin/env bash\n",
      "plugins/unkeyed/skills/run/SKILL.md": `bash "${PLUGIN_ROOT_TOKEN}/lib/state-key.sh"\n`,
    });

    const res = checkHookEnablementAndKeying(ctx);
    assert.equal(res.failures.length, 1);
    assert.ok(
      res.failures[0].includes("plugins/unkeyed/skills/run/SKILL.md") &&
        res.failures[0].includes("without shipping plugins/unkeyed/lib/state-key.sh"),
    );
  });

  it("accepts plugins declaring lib/state-key.sh in scripts/plugin-bundles.txt without a committed copy", () => {
    const root = mkdtempSync(join(tmpdir(), "hook-enablement-keying-"));
    try {
      mkdirSync(join(root, "scripts"), { recursive: true });
      writeFileSync(
        join(root, "scripts", "plugin-bundles.txt"),
        "lib/state-key.sh plugins/bundled/lib/state-key.sh\n",
      );
      const ctx = makeContext(
        {
          "plugins/bundled/skills/run/SKILL.md": `bash "${PLUGIN_ROOT_TOKEN}/lib/state-key.sh"\n`,
          "plugins/unbundled/skills/run/SKILL.md": `bash "${PLUGIN_ROOT_TOKEN}/lib/state-key.sh"\n`,
        },
        root,
      );

      const res = checkHookEnablementAndKeying(ctx);
      assert.equal(res.failures.length, 1);
      assert.ok(
        res.failures[0].includes("plugins/unbundled/skills/run/SKILL.md") &&
          res.failures[0].includes("without shipping plugins/unbundled/lib/state-key.sh"),
      );
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("accepts plugins declaring lib/state-key.sh across multiple scripts/plugin-bundles.d/*.txt files", () => {
    const root = mkdtempSync(join(tmpdir(), "hook-keying-dir-"));
    try {
      mkdirSync(join(root, "scripts", "plugin-bundles.d"), { recursive: true });
      writeFileSync(
        join(root, "scripts", "plugin-bundles.d", "a-contracts.txt"),
        "docs/contracts/x.md plugins/other/ref/x.md\n",
      );
      writeFileSync(
        join(root, "scripts", "plugin-bundles.d", "b-shell.txt"),
        "lib/state-key.sh plugins/bundled/lib/state-key.sh\n",
      );
      const ctx = makeContext(
        {
          "plugins/bundled/skills/run/SKILL.md": `bash "${PLUGIN_ROOT_TOKEN}/lib/state-key.sh"\n`,
        },
        root,
      );

      const res = checkHookEnablementAndKeying(ctx);
      assert.deepEqual(res.failures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
