import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative } from "node:path";
import { it } from "node:test";

import { checkOptionNaming } from "./option-naming.mjs";

it("fails a displayName set in a plugin manifest or a marketplace entry, and only there", () => {
  const root = mkdtempSync(join(tmpdir(), "option-naming-unit-"));
  try {
    const manifestPath = join(root, "plugins", "alpha", ".claude-plugin", "plugin.json");
    const marketplacePath = join(root, ".claude-plugin", "marketplace.json");
    const sharedOptionsPath = join(root, "schemas", "plugin-option-naming", "shared-options.json");
    const catalogEntries = [{ name: "alpha", displayName: "Alpha" }, { name: "clean" }];
    for (const [path, value] of [
      [manifestPath, { name: "alpha", displayName: "Alpha" }],
      [marketplacePath, { plugins: catalogEntries }],
      [sharedOptionsPath, {}],
    ]) {
      mkdirSync(dirname(path), { recursive: true });
      writeFileSync(path, JSON.stringify(value));
    }
    const pluginRoot = join(root, "plugins");
    const { failures } = checkOptionNaming({
      root,
      pluginRoot,
      pluginFiles: [manifestPath],
      pluginManifests: [manifestPath],
      filesIn: () => [manifestPath],
      pluginPathParts: (path) => relative(pluginRoot, path).split(/[\\/]/),
      read: (path) => readFileSync(path, "utf8"),
      formatPath: (path, message) => `${relative(root, path)}: ${message}`,
      marketplacePath,
      catalogEntries,
      base: {
        baseSha: null,
        baseRefLabel: null,
        notices: [],
        failures: [],
        readBaseFile: () => null,
      },
    });

    assert.ok(failures.some((m) => m.includes("plugins must not set displayName")));
    assert.ok(failures.some((m) => m.includes('plugin entry "alpha" must not set displayName')));
    assert.ok(!failures.some((m) => m.includes('plugin entry "clean"')));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
