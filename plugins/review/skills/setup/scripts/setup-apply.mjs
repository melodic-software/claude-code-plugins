#!/usr/bin/env node
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

function findPluginRoot(fromUrl) {
  let dir = dirname(fileURLToPath(fromUrl));
  while (!existsSync(join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const PLUGIN_ROOT = findPluginRoot(import.meta.url);
const pluginPath = (rel) => join(PLUGIN_ROOT, rel);
const pluginUrl = (rel) => pathToFileURL(pluginPath(rel));

const { run } = await import(pluginUrl("lib/setup-apply.mjs").href);

run({
  plugin: "review",
  provenance: true,
  schema: pluginPath("schemas/review.schema.json"),
  reader: pluginPath("lib/parse-concern-value.sh"),
  ref: true,
});
