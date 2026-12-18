#!/usr/bin/env node
import { existsSync as _existsSync } from "node:fs";
import { dirname as _dirname, join as _join } from "node:path";
import { fileURLToPath as _fileURLToPath, pathToFileURL as _pathToFileURL } from "node:url";

function _findPluginRoot(fromUrl) {
  let dir = _dirname(_fileURLToPath(fromUrl));
  while (!_existsSync(_join(dir, ".claude-plugin", "plugin.json"))) {
    const parent = _dirname(dir);
    if (parent === dir) throw new Error(`Could not locate plugin root from ${fromUrl}`);
    dir = parent;
  }
  return dir;
}
const _PLUGIN_ROOT = _findPluginRoot(import.meta.url);
const _pluginPath = (rel) => _join(_PLUGIN_ROOT, rel);
const _pluginUrl = (rel) => _pathToFileURL(_pluginPath(rel));

import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const { run, wholeFileReport } = await import(_pluginUrl("lib/setup-apply.mjs").href);

const PLUGIN = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
run({
  plugin: "education",
  provenance: true,
  schema: join(PLUGIN, "schemas", "education.schema.json"),
  reader: join(PLUGIN, "skills", "explain", "scripts", "parse-concern-value.sh"),
  fixedTemp: true,
  report: wholeFileReport,
});
