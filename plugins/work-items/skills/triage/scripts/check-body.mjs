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

import { readFile } from "node:fs/promises";
import { pathToFileURL } from "node:url";

const DEFAULT_CONTRACT = _pluginUrl("reference/issue-body-contract.json");

const normalize = (text) => text.trim().replace(/\s+/g, " ").toLowerCase();

function proseLines(body) {
  const lines = body.replace(/<!--[\s\S]*?-->/g, "").split(/\r?\n/);
  let fence = null;
  return lines.map((line) => {
    const marker = line.match(/^ {0,3}(`{3,}|~{3,})/);
    if (fence) {
      if (marker && marker[1][0] === fence[0] && marker[1].length >= fence.length) fence = null;
      return "";
    }
    if (marker) {
      fence = marker[1];
      return "";
    }
    return line;
  });
}

export function sections(body, levels) {
  const found = new Map();
  const open = [];
  for (const line of proseLines(body)) {
    const heading = line.match(/^ {0,3}(#{1,6})[ \t]+(.*?)[ \t#]*$/);
    if (heading) {
      const depth = heading[1].length;
      while (open.length && open.at(-1).depth >= depth) open.pop();
      if (levels.includes(depth)) {
        const section = { depth, text: [] };
        open.push(section);
        const key = normalize(heading[2]);
        if (!found.has(key)) found.set(key, section.text);
      }
      continue;
    }
    for (const section of open) section.text.push(line);
  }
  return found;
}

export function checkBody(contract, typeKey, body) {
  const type = contract.types[typeKey];
  if (!type) return { type: typeKey, unknownType: true, missing: [], empty: [] };
  const found = sections(body, contract.headingLevels);
  const missing = [];
  const empty = [];
  for (const { heading } of type.fields.filter((f) => f.required)) {
    const text = found.get(normalize(heading));
    if (!text) missing.push(heading);
    else if (["", contract.emptyAnswer].includes(text.join("\n").trim())) empty.push(heading);
  }
  return { type: typeKey, unknownType: false, missing, empty };
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const args = process.argv.slice(2);
  const flag = (name) => {
    const index = args.indexOf(name);
    return index === -1 ? undefined : args[index + 1];
  };
  const typeKey = flag("--type");
  const bodyFile = flag("--body-file");
  if (!typeKey || !bodyFile) {
    process.stderr.write(
      "usage: check-body.mjs --type <type> --body-file <path> [--contract <path>]\n",
    );
    process.exit(2);
  }
  const contract = JSON.parse(await readFile(flag("--contract") ?? DEFAULT_CONTRACT, "utf8"));
  const result = checkBody(contract, typeKey, await readFile(bodyFile, "utf8"));
  process.stdout.write(`${JSON.stringify(result)}\n`);
  const incomplete = result.missing.length > 0 || result.empty.length > 0;
  process.exit(result.unknownType ? 2 : incomplete ? 1 : 0);
}
