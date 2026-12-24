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
  if (!existsSync(plugins)) return [];
  return readdirSync(plugins, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => `plugins/${entry.name}/.claude-plugin/plugin.json`)
    .filter((rel) => existsSync(path.join(root, rel)))
    .sort();
}

const escapeRegExp = (text) => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

export function skipStringLiteral(text, start) {
  let i = start + 1;
  while (i < text.length && text[i] !== '"') {
    i += text[i] === "\\" ? 2 : 1;
  }
  return i;
}

function closingBrace(text, open) {
  let depth = 0;
  for (let i = open; i < text.length; i++) {
    const c = text[i];
    if (c === '"') i = skipStringLiteral(text, i);
    else if (c === "{") depth++;
    else if (c === "}" && --depth === 0) return i;
  }
  return -1;
}

export function setOptionField(text, key, field, value) {
  const userConfig = text.indexOf('"userConfig"');
  const option = new RegExp(String.raw`${escapeRegExp(JSON.stringify(key))}\s*:\s*\{`, "g");
  option.lastIndex = userConfig;
  const found = userConfig === -1 ? null : option.exec(text);
  if (!found) throw new Error(`sync-shared-plugin-options: no userConfig "${key}" object`);
  const open = found.index + found[0].length - 1;
  const close = closingBrace(text, open);
  if (close === -1)
    throw new Error(`sync-shared-plugin-options: userConfig "${key}" is not closed`);
  const body = text.slice(open, close + 1);
  const replaced = body.replace(
    new RegExp(String.raw`("${field}"\s*:\s*)${STRING_VALUE}`),
    (_, lead) => lead + JSON.stringify(value),
  );
  const result = text.slice(0, open) + replaced + text.slice(close + 1);
  if (JSON.parse(result).userConfig?.[key]?.[field] !== value) {
    throw new Error(`sync-shared-plugin-options: could not rewrite userConfig "${key}" ${field}`);
  }
  return result;
}

const CONSTANTS = {
  branding: { rel: "lib/view-registry.mjs", name: "BRANDING_USER_CONFIG_OPTION" },
};
const UNCLOSED = Symbol("unclosed");
export const TITLE_LIMIT = 28;

function entryProblem(key, entry) {
  const shaped =
    entry !== null &&
    typeof entry === "object" &&
    !Array.isArray(entry) &&
    typeof entry.title === "string" &&
    (!Object.hasOwn(entry, "description") || typeof entry.description === "string");
  if (!shaped)
    return `entry "${key}" must be an object with a string title and an optional string description`;
  const length = [...entry.title].length;
  if (length > TITLE_LIMIT) {
    return `entry "${key}" title "${entry.title}" is ${length} characters, over the ${TITLE_LIMIT}-character limit; a shared title is never baselined`;
  }
  return null;
}

function readSource(root) {
  const file = path.join(root, SOURCE);
  if (!existsSync(file)) return { problem: "missing" };
  try {
    const shared = JSON.parse(readFileSync(file, "utf8"));
    if (shared !== null && typeof shared === "object" && !Array.isArray(shared)) return { shared };
    return { problem: "must be a JSON object of entries" };
  } catch (error) {
    return { problem: `must be a JSON object of entries (${error.message})` };
  }
}

function constantBody(text, name) {
  const head = `export const ${name} = Object.freeze(`;
  const at = text.indexOf(head);
  if (at === -1) return null;
  const open = at + head.length;
  const close = closingBrace(text, open);
  return close === -1 ? UNCLOSED : [open, close + 1];
}

function constantFields(text, name) {
  const span = constantBody(text, name);
  if (span === null || span === UNCLOSED) return span;
  const body = text.slice(...span);
  const fields = {};
  for (const field of FIELDS) {
    const literal = new RegExp(String.raw`\b${field}:\s*(${STRING_VALUE})`).exec(body)?.[1];
    if (literal !== undefined) fields[field] = JSON.parse(literal);
  }
  return fields;
}

function setConstantField(text, name, field, value) {
  const [open, close] = constantBody(text, name);
  const body = text
    .slice(open, close)
    .replace(
      new RegExp(String.raw`(\b${field}:\s*)${STRING_VALUE}`),
      (_, lead) => lead + JSON.stringify(value),
    );
  const result = text.slice(0, open) + body + text.slice(close);
  if (constantFields(result, name)[field] !== value) {
    throw new Error(`sync-shared-plugin-options: could not rewrite ${name} ${field}`);
  }
  return result;
}

function collectManifestDeclarations(root, log) {
  const declaredBy = new Map();
  const texts = new Map();
  let errors = 0;
  for (const rel of manifests(root)) {
    const text = readFileSync(path.join(root, rel), "utf8");
    let manifest;
    try {
      manifest = JSON.parse(text);
    } catch (error) {
      log(`${rel}: not valid JSON (${error.message})`);
      errors++;
      continue;
    }
    texts.set(rel, text);
    for (const key of Object.keys(manifest.userConfig ?? {})) {
      if (!declaredBy.has(key)) declaredBy.set(key, []);
      declaredBy.get(key).push({
        rel,
        plugin: manifest.name,
        label: `userConfig "${key}"`,
        fields: manifest.userConfig[key],
        set: (current, field, value) => setOptionField(current, key, field, value),
      });
    }
  }
  return { declaredBy, texts, errors };
}

function resolveConstantCopy({ root, key, texts, log }) {
  const constant = Object.hasOwn(CONSTANTS, key) ? CONSTANTS[key] : null;
  if (!constant) return { copy: null, error: false };
  const file = path.join(root, constant.rel);
  const text = existsSync(file) ? readFileSync(file, "utf8") : "";
  const fields = constantFields(text, constant.name);
  if (fields === null) {
    log(`${constant.rel}: no ${constant.name} constant to hold the "${key}" entry`);
    return { copy: null, error: true };
  }
  if (fields === UNCLOSED) {
    log(`${constant.rel}: ${constant.name} is not closed`);
    return { copy: null, error: true };
  }
  texts.set(constant.rel, text);
  return {
    copy: {
      rel: constant.rel,
      label: constant.name,
      fields,
      set: (current, field, value) => setConstantField(current, constant.name, field, value),
    },
    error: false,
  };
}

function syncEntryCopies({ root, entry, copies, texts, check, log }) {
  let stale = 0;
  const activeFields = FIELDS.filter((name) => Object.hasOwn(entry, name));
  for (const { rel, label, fields, set } of copies) {
    for (const field of activeFields) {
      if (fields?.[field] === entry[field]) continue;
      stale++;
      if (check) {
        log(
          `${rel}: ${label} ${field} is ${JSON.stringify(fields?.[field])}, want ${JSON.stringify(entry[field])} from ${SOURCE}`,
        );
      } else {
        texts.set(rel, set(texts.get(rel), field, entry[field]));
        writeFileSync(path.join(root, rel), texts.get(rel));
        log(`sync-shared-plugin-options: rewrote ${label} ${field} in ${rel}`);
      }
    }
  }
  return stale;
}

function countUndeclaredSharedKeys(declaredBy, shared, log) {
  let errors = 0;
  for (const [key, copies] of declaredBy) {
    if (copies.length >= 2 && !Object.hasOwn(shared, key)) {
      const names = copies.map((copy) => copy.plugin).join(", ");
      log(
        `${SOURCE}: userConfig "${key}" is declared by ${copies.length} plugins (${names}) but has no entry; add one`,
      );
      errors++;
    }
  }
  return errors;
}

function processSharedEntry({ root, key, entry, declaredBy, texts, check, log }) {
  const entryErr = entryProblem(key, entry);
  if (entryErr) {
    log(`${SOURCE}: ${entryErr}`);
    return { errors: 1, stale: 0 };
  }
  const copies = [...(declaredBy.get(key) ?? [])];
  if (copies.length < 2) {
    log(
      `${SOURCE}: entry "${key}" is declared by ${copies.length} plugins, not two or more; remove the entry`,
    );
    return { errors: 1, stale: 0 };
  }
  const resolved = resolveConstantCopy({ root, key, texts, log });
  if (resolved.copy) copies.push(resolved.copy);
  return {
    errors: resolved.error ? 1 : 0,
    stale: syncEntryCopies({ root, entry, copies, texts, check, log }),
  };
}

export function main(argv, root = ROOT, log = (line) => process.stdout.write(`${line}\n`)) {
  const check = argv.length === 1 && argv[0] === "--check";
  if (argv.length && !check) {
    process.stderr.write("usage: node scripts/sync-shared-plugin-options.mjs [--check]\n");
    return 2;
  }
  const { shared, problem } = readSource(root);
  if (problem) {
    log(`${SOURCE}: ${problem}`);
    return 1;
  }
  const { declaredBy, texts, errors: manifestErrors } = collectManifestDeclarations(root, log);
  if (manifestErrors > 0) return 1;

  let errors = countUndeclaredSharedKeys(declaredBy, shared, log);
  let stale = 0;
  for (const [key, entry] of Object.entries(shared)) {
    const res = processSharedEntry({ root, key, entry, declaredBy, texts, check, log });
    errors += res.errors;
    stale += res.stale;
  }
  if (check && stale) {
    log(
      `sync-shared-plugin-options: ${stale} ${stale === 1 ? "copy" : "copies"} stale; run node scripts/sync-shared-plugin-options.mjs`,
    );
  }
  return errors > 0 || (check && stale > 0) ? 1 : 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url))
  process.exitCode = main(process.argv.slice(2));
