import assert from "node:assert/strict";
import { copyFileSync, mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

import { createPluginPaths, findPluginRoot } from "./plugin-root.mjs";
import { tempDir } from "./test-tmp.mjs";

test("findPluginRoot locates nearest ancestor containing .claude-plugin/plugin.json", () => {
  const root = tempDir("plugin-root-find-");
  try {
    const pluginDir = join(root, "demo-plugin");
    const nested = join(pluginDir, "skills", "alpha", "scripts");
    mkdirSync(join(pluginDir, ".claude-plugin"), { recursive: true });
    mkdirSync(nested, { recursive: true });
    writeFileSync(join(pluginDir, ".claude-plugin", "plugin.json"), '{"name":"demo-plugin"}\n');
    const scriptFile = join(nested, "run.mjs");
    writeFileSync(scriptFile, "");

    assert.equal(findPluginRoot(pathToFileURL(scriptFile).href), pluginDir);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("findPluginRoot throws a descriptive error when no plugin manifest exists", () => {
  const root = tempDir("plugin-root-missing-");
  try {
    const fileUrl = pathToFileURL(join(root, "orphan.mjs")).href;
    assert.throws(() => findPluginRoot(fileUrl), /Could not locate plugin root/);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("createPluginPaths resolves pluginRoot, pluginPath, and pluginUrl eagerly by default", () => {
  const root = tempDir("plugin-root-eager-");
  try {
    const pluginDir = join(root, "my-plugin");
    const nested = join(pluginDir, "skills", "beta", "scripts");
    mkdirSync(join(pluginDir, ".claude-plugin"), { recursive: true });
    mkdirSync(nested, { recursive: true });
    writeFileSync(join(pluginDir, ".claude-plugin", "plugin.json"), '{"name":"my-plugin"}\n');
    const scriptUrl = pathToFileURL(join(nested, "entry.mjs")).href;

    const { pluginRoot, pluginPath, pluginUrl } = createPluginPaths(scriptUrl);
    assert.equal(pluginRoot, pluginDir);
    assert.equal(pluginPath("lib/config-cascade.mjs"), join(pluginDir, "lib/config-cascade.mjs"));
    assert.equal(
      pluginUrl("lib/config-cascade.mjs").href,
      pathToFileURL(join(pluginDir, "lib/config-cascade.mjs")).href,
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("createPluginPaths with lazy=true defers root lookup until first access", () => {
  const root = tempDir("plugin-root-lazy-");
  try {
    const scriptUrl = pathToFileURL(join(root, "skills", "x", "scripts", "s.mjs")).href;
    const paths = createPluginPaths(scriptUrl, { lazy: true });
    assert.throws(
      () => paths.pluginPath("reference/defaults.yaml"),
      /Could not locate plugin root/,
    );

    mkdirSync(join(root, ".claude-plugin"), { recursive: true });
    writeFileSync(join(root, ".claude-plugin", "plugin.json"), '{"name":"late-plugin"}\n');

    assert.equal(paths.pluginRoot, root);
    assert.equal(
      paths.pluginPath("reference/defaults.yaml"),
      join(root, "reference/defaults.yaml"),
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("bundled module default helpers resolve relative to the bundled copy's enclosing plugin", async () => {
  const root = tempDir("plugin-root-bundled-");
  try {
    const pluginDir = join(root, "bundled-plugin");
    const scriptDir = join(pluginDir, "skills", "run", "scripts");
    mkdirSync(join(pluginDir, ".claude-plugin"), { recursive: true });
    mkdirSync(scriptDir, { recursive: true });
    writeFileSync(join(pluginDir, ".claude-plugin", "plugin.json"), '{"name":"bundled-plugin"}\n');
    const bundledCopy = join(scriptDir, "plugin-root.mjs");
    copyFileSync(fileURLToPath(new URL("./plugin-root.mjs", import.meta.url)), bundledCopy);

    const mod = await import(pathToFileURL(bundledCopy).href);
    assert.equal(mod.getPluginRoot(), pluginDir);
    assert.equal(mod.pluginPath("lib/foo.mjs"), join(pluginDir, "lib/foo.mjs"));
    assert.equal(
      mod.pluginUrl("lib/foo.mjs").href,
      pathToFileURL(join(pluginDir, "lib/foo.mjs")).href,
    );
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
