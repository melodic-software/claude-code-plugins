#!/usr/bin/env node

import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const SOURCE = "docs/contracts/plugin-option-naming/shared-options.json";
const FIELDS = ["title", "description"];
const STRING_VALUE = String.raw`"(?:[^"\\]|\\.)*"`;

function manifests(root) {
  const plugins = path.join(root, "plugins");
  return readdirSync(plugins, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => `plugins/${entry.name}/.claude-plugin/plugin.json`)
    .filter((rel) => existsSync(path.join(root, rel)))
    .sort();
}

function closingBrace(text, open) {
  let depth = 0;
  for (let i = open; i < text.length; i++) {
    const c = text[i];
    if (c === '"') {
      for (i++; text[i] !== '"'; i++) if (text[i] === "\\") i++;
    } else if (c === "{") depth++;
    else if (c === "}" && --depth === 0) return i;
  }
  throw new Error("sync-shared-plugin-options: unbalanced braces");
}

export function setOptionField(text, key, field, value) {
  const userConfig = text.indexOf('"userConfig"');
  const option = new RegExp(String.raw`"${key}"\s*:\s*\{`, "g");
  option.lastIndex = userConfig;
  const found = userConfig === -1 ? null : option.exec(text);
  if (!found) throw new Error(`sync-shared-plugin-options: no userConfig "${key}" object`);
  const open = found.index + found[0].length - 1;
  const close = closingBrace(text, open);
  const body = text.slice(open, close + 1);
  const replaced = body.replace(new RegExp(String.raw`("${field}"\s*:\s*)${STRING_VALUE}`), (_, lead) => lead + JSON.stringify(value));
  const result = text.slice(0, open) + replaced + text.slice(close + 1);
  if (JSON.parse(result).userConfig?.[key]?.[field] !== value) {
    throw new Error(`sync-shared-plugin-options: could not rewrite userConfig "${key}" ${field}`);
  }
  return result;
}

export function main(argv, root = ROOT, log = (line) => process.stdout.write(`${line}\n`)) {
  const check = argv.length === 1 && argv[0] === "--check";
  if (argv.length && !check) {
    process.stderr.write("usage: node scripts/sync-shared-plugin-options.mjs [--check]\n");
    return 2;
  }
  const shared = JSON.parse(readFileSync(path.join(root, SOURCE), "utf8"));
  const declaredBy = new Map();
  const texts = new Map();
  for (const rel of manifests(root)) {
    const text = readFileSync(path.join(root, rel), "utf8");
    const manifest = JSON.parse(text);
    texts.set(rel, text);
    for (const key of Object.keys(manifest.userConfig ?? {})) {
      if (!declaredBy.has(key)) declaredBy.set(key, []);
      declaredBy.get(key).push({ rel, plugin: manifest.name, option: manifest.userConfig[key] });
    }
  }

  let errors = 0;
  for (const [key, copies] of declaredBy) {
    if (copies.length >= 2 && !(key in shared)) {
      const names = copies.map((copy) => copy.plugin).join(", ");
      log(`${SOURCE}: userConfig "${key}" is declared by ${copies.length} plugins (${names}) but has no entry; add one`);
      errors++;
    }
  }
  let stale = 0;
  for (const [key, entry] of Object.entries(shared)) {
    const copies = declaredBy.get(key) ?? [];
    if (copies.length < 2) {
      log(`${SOURCE}: entry "${key}" is declared by ${copies.length} plugins, not two or more; remove the entry`);
      errors++;
      continue;
    }
    for (const { rel, option } of copies) {
      for (const field of FIELDS.filter((name) => name in entry)) {
        if (option[field] === entry[field]) continue;
        stale++;
        if (check) {
          log(`${rel}: userConfig "${key}" ${field} is ${JSON.stringify(option[field])}, want ${JSON.stringify(entry[field])} from ${SOURCE}`);
        } else {
          texts.set(rel, setOptionField(texts.get(rel), key, field, entry[field]));
          writeFileSync(path.join(root, rel), texts.get(rel));
          log(`sync-shared-plugin-options: rewrote userConfig "${key}" ${field} in ${rel}`);
        }
      }
    }
  }
  if (check && stale) {
    log(`sync-shared-plugin-options: ${stale} ${stale === 1 ? "copy" : "copies"} stale; run node scripts/sync-shared-plugin-options.mjs`);
  }
  return errors || (check && stale) ? 1 : 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) process.exitCode = main(process.argv.slice(2));
