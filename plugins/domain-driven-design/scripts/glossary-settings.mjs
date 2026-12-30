#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve as resolvePath } from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { readLayers, resolve } from "./lib/config-cascade.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const PLUGIN = "domain-driven-design";
const DEFAULT_HOME = "docs/conventions";
const NO_HOME = join(ROOT, "no-convention-home");

const { values: opts } = parseArgs({
  options: {
    project: { type: "string" },
    home: { type: "string", default: homedir() },
    "user-config": { type: "string" },
  },
});

const STDIN_FD = 0;
const readJson = (file) => JSON.parse(readFileSync(file, "utf8"));
const readNameValueLines = (fd) =>
  Object.fromEntries(
    readFileSync(fd, "utf8")
      .split(/\r?\n/u)
      .filter((line) => line.includes("="))
      .map((line) => [line.slice(0, line.indexOf("=")), line.slice(line.indexOf("=") + 1)]),
  );
const schema = readJson(join(ROOT, "schemas/domain-driven-design.schema.json"));
const KEYS = ["glossary_file", "glossary_map_file"];
const manifestConfig = readJson(join(ROOT, ".claude-plugin/plugin.json")).userConfig;
const defaults = Object.fromEntries(KEYS.map((key) => [key, manifestConfig[key].default]));
const isFileName = (key, value) =>
  typeof value === "string" && new RegExp(schema.properties[key].pattern, "u").test(value);
const notFileName = (key, value) =>
  `"${key}": ${JSON.stringify(value)} is not a file name; a value names a file, never a path`;

function gitRoot(dir) {
  const r = spawnSync("git", ["-C", dir, "rev-parse", "--show-toplevel"], {
    cwd: ROOT,
    encoding: "utf8",
  });
  return r.status === 0 ? r.stdout.trim() : dir;
}
const project = resolvePath(opts.project ?? gitRoot(process.cwd()));

function conventionHome() {
  const r = spawnSync("bash", [join(ROOT, "lib/resolve-convention-home.sh"), "--root", project], {
    cwd: ROOT,
    encoding: "utf8",
    timeout: 15_000,
  });
  if (r.status === 0) return { home: r.stdout.trim() };
  if (r.status === 1) return { home: DEFAULT_HOME };
  if (r.status === 4)
    return {
      home: null,
      skipped: "the repository declined a convention home; the team and local layers are not read",
    };
  if (r.status === 5)
    return {
      home: null,
      skipped:
        "convention home not applicable (the project is $HOME, an ancestor of it, or outside git); the team and local layers are not read",
    };
  const cause = r.error?.code || r.stderr?.trim().split("\n").at(-1) || `exit ${r.status}`;
  return {
    home: null,
    error: `convention home unresolved (${cause}); the team and local layers are not read`,
  };
}

function userConfig(file) {
  if (!file) return { value: undefined, errors: [], keys: [] };
  let value;
  try {
    value = file === "-" ? readNameValueLines(STDIN_FD) : readJson(file);
  } catch (e) {
    return {
      value: undefined,
      errors: [`userConfig (${file}): unreadable or not JSON (${e.code ?? "parse error"})`],
      keys: [null],
    };
  }
  const errors = [];
  const keys = [];
  const kept = {};
  for (const [key, v] of Object.entries(value ?? {})) {
    const unset =
      v === "" || v === null || (typeof v === "string" && v.startsWith("${user_config."));
    if (KEYS.includes(key) && !unset && !isFileName(key, v)) {
      errors.push(`userConfig (${file}): ${notFileName(key, v)}`);
      keys.push(key);
    } else kept[key] = v;
  }
  return { value: kept, errors, keys };
}

const { home, error, skipped } = conventionHome();
const user = userConfig(opts["user-config"]);
const cascade = {
  plugin: PLUGIN,
  projectRoot: project,
  home: home ?? NO_HOME,
  schema,
  userConfig: user.value,
  userHome: opts.home,
};
const { layers, legacy } = resolve({ ...cascade, defaults });
const layer = (name) => layers.find((l) => l.name === name);
if (user.errors.length) {
  const u = layer("userConfig");
  Object.assign(u, {
    state: "invalid",
    errors: [...u.errors, ...user.errors],
    error_keys: [...u.error_keys, ...user.keys],
  });
}
if (home === null) for (const name of ["team", "local"]) layer(name).path = null;

const values = { ...defaults };
const provenance = Object.fromEntries(KEYS.map((key) => [key, "default"]));
for (const { name, values: set } of readLayers(cascade).layers) {
  const l = layer(name);
  for (const key of KEYS) {
    if (Object.hasOwn(set, key) && !isFileName(key, set[key])) {
      l.state = "invalid";
      l.errors.push(`${name} (${l.path}): ${notFileName(key, set[key])}`);
      l.error_keys.push(key);
    }
    if (l.error_keys.includes(key)) {
      if (name !== "team") continue;
      values[key] = defaults[key];
      provenance[key] = "default";
    } else if (Object.hasOwn(set, key)) {
      values[key] = set[key];
      provenance[key] = name;
    }
  }
}
const report = {
  values,
  provenance,
  layers,
  legacy,
  home,
  ...(error && { home_error: error }),
  ...(skipped && { home_skipped: skipped }),
};
process.stdout.write(`${JSON.stringify(report)}\n`);
