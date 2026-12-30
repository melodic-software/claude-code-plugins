#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, isAbsolute, join, relative, resolve as resolvePath } from "node:path";
import { fileURLToPath } from "node:url";

import { resolve as cascade } from "./config-cascade.mjs";
import { parse } from "./yaml-subset.mjs";

const PLUGIN = "prototype";
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const DEFAULT_HOME = "docs/conventions";
const NAME = /^[a-z][a-z0-9-]{0,31}$/;
const REQUIRED = ["variants", "screens", "states", "evidence"];
const LISTS = ["extra_states", "offers", "phrases"];
const LAYER = { defaults: "default", userConfig: "userConfig", team: "team", local: "personal" };

export function loadSchema(path = join(ROOT, "schemas/prototype.schema.json")) {
  const schema = JSON.parse(readFileSync(path, "utf8"));
  const inline = (node) => {
    if (Array.isArray(node)) return node.map(inline);
    if (node === null || typeof node !== "object") return node;
    const ref = typeof node.$ref === "string" && /^#\/\$defs\/([^/]+)$/.exec(node.$ref);
    if (ref) return inline(schema.$defs[ref[1]]);
    return Object.fromEntries(
      Object.entries(node)
        .filter(([k]) => k !== "$defs")
        .map(([k, v]) => [k, inline(v)]),
    );
  };
  return inline(schema);
}

export function loadDefaults(schema, path = join(ROOT, "reference/levels.default.yaml")) {
  return {
    level: schema.properties.level.default,
    levels: parse(readFileSync(path, "utf8")).levels,
  };
}

const errorsOf = (out, keep) =>
  out.layers.flatMap(({ errors, error_keys }) =>
    errors.filter((_, i) => keep(error_keys[i] ?? null)),
  );

function completeLevels(levels, schema) {
  const optional = Object.entries(schema.properties.levels.additionalProperties.properties)
    .filter(([, d]) => d.default !== undefined)
    .map(([k, d]) => [k, d.default]);
  const complete = {};
  const notices = [];
  for (const [name, raw] of Object.entries(levels)) {
    const missing = REQUIRED.filter((d) => raw?.[d] === undefined);
    if (!NAME.test(name))
      notices.push(
        `level ${JSON.stringify(name)}: a level name is lowercase letters, digits and hyphens, at most 32; not a level`,
      );
    else if (missing.length)
      notices.push(`level ${name}: sets no ${missing.join(", ")}; not a level`);
    else
      complete[name] = {
        ...Object.fromEntries([...LISTS.map((d) => [d, []]), ...optional]),
        ...raw,
      };
  }
  return { complete, notices };
}

function defaultChoice(resolved, complete) {
  const { level } = resolved.values;
  const source = resolved.provenance.level ?? "defaults";
  if (Object.hasOwn(complete, level)) {
    const path = resolved.layers.find((l) => l.name === source)?.path ?? null;
    return { level, layer: LAYER[source], path, notices: [] };
  }
  return {
    level: "standard",
    layer: "default",
    path: null,
    notices: [
      `the default level ${JSON.stringify(level)} is not a complete level; standard is used`,
    ],
  };
}

const isGiven = (level) => level !== null && level !== undefined && level !== "";

export function resolveLevel(
  { projectRoot, home, userConfig = null, prompt = null, argument = null },
  { schema = loadSchema(), defaults = loadDefaults(schema) } = {},
) {
  const scratch = mkdtempSync(join(tmpdir(), "prototype-settings-"));
  try {
    const run = (s) =>
      cascade({
        plugin: PLUGIN,
        projectRoot,
        home: home ?? scratch,
        schema: s,
        defaults,
        userConfig: { level: userConfig ?? "" },
        userHome: scratch,
      });
    const first = run(schema);
    const notices = errorsOf(first, (key) => key !== "level");
    const { complete, notices: rejected } = completeLevels(first.values.levels ?? {}, schema);
    notices.push(...rejected);
    const names = Object.keys(complete);
    const second = run({
      ...schema,
      properties: { ...schema.properties, level: { ...schema.properties.level, enum: names } },
    });
    notices.push(...errorsOf(second, (key) => key === "level"));

    const chosen = defaultChoice(second, complete);
    let { level, layer, path } = chosen;
    notices.push(...chosen.notices);
    const overrides = [
      [prompt, "prompt"],
      [argument, "argument"],
    ].filter(([given]) => isGiven(given));
    for (const [given, from] of overrides) {
      if (Object.hasOwn(complete, given)) [level, layer, path] = [given, from, null];
      else
        notices.push(
          `${from} level ${JSON.stringify(given)} is not one of ${names.join(", ")}; ignored`,
        );
    }
    const shown =
      path && isAbsolute(path) ? relative(projectRoot, path).split("\\").join("/") : path;
    const phrases = Object.fromEntries(names.map((n) => [n, complete[n].phrases]));
    return { level, layer, path: shown, definition: complete[level], phrases, notices };
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }
}

export const reportLine = ({ level, layer }) => `level: ${level} (${layer})`;

function conventionHome(project) {
  const r = spawnSync("bash", [join(ROOT, "lib/resolve-convention-home.sh"), "--root", project], {
    cwd: ROOT,
    encoding: "utf8",
    timeout: 15_000,
  });
  if (r.status === 0) return { home: r.stdout.trim() };
  if (r.status === 1) return { home: DEFAULT_HOME };
  if (r.status === 4) return { home: null, why: "the repository declined a convention home" };
  if (r.status === 5) return { home: null, why: "no convention home applies to this project" };
  const cause = r.error?.code || r.stderr?.trim().split("\n").at(-1) || `exit ${r.status}`;
  return { home: null, why: `the convention home is unresolved (${cause})` };
}

function gitRoot(dir) {
  const r = spawnSync("git", ["-C", dir, "rev-parse", "--show-toplevel"], { encoding: "utf8" });
  return r.status === 0 ? r.stdout.trim() : dir;
}

const USAGE =
  "usage: prototype-settings.mjs resolve --option <user_config.level> [--prompt <name>] [--argument <name>] [--project DIR]\n";

export function main(argv) {
  const [action, ...rest] = argv;
  const flags = {
    "--option": "userConfig",
    "--prompt": "prompt",
    "--argument": "argument",
    "--project": "project",
  };
  const request = {};
  for (let i = 0; i < rest.length; i += 2) {
    const key = flags[rest[i]];
    if (!key || rest[i + 1] === undefined || Object.hasOwn(request, key)) return usage();
    request[key] = rest[i + 1];
  }
  if (action !== "resolve" || request.userConfig === undefined) return usage();
  const projectRoot = resolvePath(request.project ?? gitRoot(process.cwd()));
  const { home, why } = conventionHome(projectRoot);
  const resolution = resolveLevel({
    projectRoot,
    home,
    userConfig: request.userConfig,
    prompt: request.prompt,
    argument: request.argument,
  });
  if (home === null) resolution.notices.unshift(`${why}, so no settings file is read`);
  const notices = resolution.notices.map((n) => `notice: ${n}`);
  process.stdout.write(
    `${JSON.stringify(resolution)}\n${[reportLine(resolution), ...notices].join("\n")}\n`,
  );
  return 0;
}

function usage() {
  process.stderr.write(USAGE);
  return 2;
}

if (process.argv[1] && resolvePath(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv.slice(2));
}
