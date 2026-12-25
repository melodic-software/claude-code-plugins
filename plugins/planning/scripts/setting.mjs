#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { readLayers } from "../lib/config-cascade.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const PLUGIN = "planning";
const DEFAULT_HOME = "docs/conventions";
const KEYS = new Set(["native_suggestions", "ask_when", "domain_docs"]);
const DROPPED_LAYER_VALUE = { native_suggestions: "on" };
const UNSET_OPTION_VALUE = { native_suggestions: "auto" };
const LAYER_NAMES = { userConfig: "user", team: "team", local: "personal" };
const USAGE =
  "usage: setting.mjs get <key> [--user <userConfig value>] [--default <value when no layer sets it>] [--root <repository>]\n";

const readJson = (path) => JSON.parse(readFileSync(join(ROOT, path), "utf8"));

function projectRoot(given) {
  const start = given || process.env.CLAUDE_PROJECT_DIR || process.cwd();
  const r = spawnSync("git", ["-C", start, "rev-parse", "--show-toplevel"], { encoding: "utf8" });
  return r.status === 0 ? r.stdout.trim() : start;
}

function conventionHome(root) {
  const r = spawnSync("bash", [join(ROOT, "lib/resolve-convention-home.sh"), "--root", root], {
    cwd: root,
    encoding: "utf8",
    timeout: 15_000,
  });
  if (r.status === 0) return { home: r.stdout.trim() };
  if (r.status === 1 || r.status === 4) return { home: DEFAULT_HOME };
  if (r.status === 5) return { home: null };
  const cause = r.error?.code || r.stderr?.trim().split("\n").at(-1) || `exit ${r.status}`;
  return { home: null, why: `file layers skipped: the convention home is unresolved (${cause})` };
}

function resolveKey({ key, user, root, schema, unset }) {
  const hasOption = Object.hasOwn(readJson(".claude-plugin/plugin.json").userConfig ?? {}, key);
  const fallback = DROPPED_LAYER_VALUE[key] ?? schema.properties[key].default;
  const { home, why } = conventionHome(root);
  const { layers } = readLayers({
    plugin: PLUGIN,
    projectRoot: home ? root : null,
    home: home ?? DEFAULT_HOME,
    schema,
    userConfig:
      hasOption && user !== undefined && user !== UNSET_OPTION_VALUE[key]
        ? { [key]: user }
        : undefined,
  });
  const notes = why ? [why] : [];
  let value = unset ?? fallback;
  let from = "default";
  for (const layer of layers) {
    const name = LAYER_NAMES[layer.name] ?? layer.name;
    const failed = layer.errors.filter(
      (_, i) => layer.error_keys[i] === null || layer.error_keys[i] === key,
    );
    if (failed.length) {
      value = fallback;
      from = "default";
      for (const message of failed) notes.push(`dropped ${name} layer: ${message}`);
    } else if (Object.hasOwn(layer.values, key)) {
      value = layer.values[key];
      from = layer.name === "userConfig" && value === (unset ?? fallback) ? "default" : name;
    }
  }
  return { value, from, notes };
}

function main(argv) {
  let parsed;
  try {
    parsed = parseArgs({
      args: argv,
      allowPositionals: true,
      options: { user: { type: "string" }, default: { type: "string" }, root: { type: "string" } },
    });
  } catch (e) {
    process.stderr.write(`setting: ${e.message}\n${USAGE}`);
    return 2;
  }
  const [command, key, ...rest] = parsed.positionals;
  if (command !== "get" || !key || rest.length) {
    process.stderr.write(USAGE);
    return 2;
  }
  if (!KEYS.has(key)) {
    process.stderr.write(
      `setting: ${JSON.stringify(key)} is not a key this command resolves (${[...KEYS].join(", ")})\n`,
    );
    return 2;
  }
  const schema = readJson("schemas/planning.schema.json");
  const unset = parsed.values.default;
  const allowed = schema.properties[key].enum;
  if (unset !== undefined && !allowed.includes(unset)) {
    process.stderr.write(
      `setting: --default ${JSON.stringify(unset)} is not a ${key} value (${allowed.join(", ")})\n`,
    );
    return 2;
  }
  const { value, from, notes } = resolveKey({
    key,
    user: parsed.values.user,
    root: projectRoot(parsed.values.root),
    schema,
    unset,
  });
  process.stdout.write(`${key}=${value} (${from})\n`);
  for (const note of notes) process.stdout.write(`${key}: ${note}\n`);
  return 0;
}

process.exitCode = main(process.argv.slice(2));
