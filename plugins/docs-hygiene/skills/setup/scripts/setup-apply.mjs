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
const { run } = await import(_pluginUrl("lib/setup-apply.mjs").href);

const PLUGIN = join(dirname(fileURLToPath(import.meta.url)), "..", "..", "..");

function report({ rel, keys, problems, value }) {
  const parseError = problems.some((p) => p.kind === "parse");
  const badKeys = new Set(problems.map((p) => p.key));
  const out = problems.map((p) => `WARN ${rel}: ${p.msg}\n`);
  for (const k of Object.keys(keys)) {
    if (parseError || badKeys.has(k)) {
      const def = Array.isArray(keys[k].default) ? "[]" : keys[k].default;
      out.push(`WARN ${k}: dropped from ${rel}; resolves to its default, ${def}, not to userConfig\n`);
    } else {
      out.push(`PASS ${k}: ${value(k) || "(unset)"}\n`);
    }
  }
  process.stdout.write(out.join(""));
  return problems.length ? 1 : 0;
}

run({
  plugin: "docs-hygiene",
  provenance: true,
  schema: join(PLUGIN, "schemas", "docs-hygiene.schema.json"),
  reader: join(PLUGIN, "lib", "parse-concern-value.sh"),
  fixedTemp: true,
  report,
});
