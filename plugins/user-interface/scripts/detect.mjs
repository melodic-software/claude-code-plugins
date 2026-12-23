#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, lstatSync, mkdtempSync, readdirSync, readFileSync, readlinkSync, realpathSync, rmSync, statSync, symlinkSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { dirname, extname, isAbsolute, join, relative, resolve as resolvePath, sep } from "node:path";
import { parseArgs } from "node:util";
import { fileURLToPath } from "node:url";
import { readLayers, resolve } from "./lib/config-cascade.mjs";
import { installed } from "./lib/installed.mjs";
import { routeChoices } from "./lib/route-choices.mjs";
import { validate } from "./lib/routing-validate.mjs";
import { walkFiles } from "./lib/walk.mjs";
import { parse as parseYaml } from "./lib/yaml-subset.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const ROUTING = join(ROOT, "reference/routing.json");
const CONCERNS = join(ROOT, "reference/concerns.json");
const PLUGIN = "user-interface";
const DEFAULT_HOME = "docs/conventions";

const PACKAGES = [
  "@mui/", "@chakra-ui/", "@mantine/", "@radix-ui/", "@fluentui/", "@carbon/", "@primer/", "@storybook/",
  "@angular/material", "@material/web", "@headlessui/react", "@adobe/react-spectrum", "antd", "bootstrap",
  "react-bootstrap", "vuetify", "tailwindcss", "daisyui", "styled-components", "@emotion/react",
  "chalk", "kleur", "picocolors", "ink", "@clack/prompts", "@inquirer/prompts", "ora", "boxen", "cli-table3", "blessed", "figlet",
];
/** The stacks a routing row's `stack` may name, each the name of the package a project on it depends on. */
const STACKS = ["expo"];
/** Expo also publishes its plugin from its own marketplace: https://docs.expo.dev/skills/ */
const VENDOR_COPIES = { "expo@claude-plugins-official": ["expo@expo-plugins"] };
const TOKEN_FILE = /(^|[.-])tokens?\.json$|\.tokens$|^style-dictionary\.config\./i;
const TOKEN_DIRS = ["", "tokens", "design", "styles", "src/styles"];
const DOC_FILE = /^(design|design-system|styleguide|style-guide)\.md$/i;
const DOC_DIRS = ["", "docs"];
/** The top-level keys of https://github.com/google-labs-code/design.md/blob/main/docs/spec.md#schema
 * (as of 2026-12-13; recheck when that spec's version leaves alpha). */
const DESIGN_DOC_TOKENS = ["colors", "typography", "rounded", "spacing", "motion", "components"];
const DESIGN_DOC_KEYS = ["version", "name", "description", "omitted", ...DESIGN_DOC_TOKENS];
const BROWSERSLIST_FILES = [".browserslistrc", "browserslist"];
const BROWSERSLIST_MAX_BYTES = 64 * 1024;
const STYLELINT_CONFIG = /^(\.stylelintrc(\.(json|ya?ml|js|cjs|mjs))?|stylelint\.config\.(js|cjs|mjs|ts|cts|mts))$/;
const ESLINT_CONFIG = /^eslint\.config\.(js|cjs|mjs|ts|cts|mts)$/;
const ESLINT_CSS = ["@eslint/css", "eslint-plugin-css"];
const CSS_IN_JS = ["styled-components", "@emotion/react", "@emotion/styled", "@vanilla-extract/css", "@stitches/react", "@linaria/core", "@pandacss/dev"];
const STYLE_EXT = { ".css": "css", ".scss": "scss", ".sass": "sass", ".less": "less", ".styl": "stylus" }; // spellchecker:disable-line
const COMPONENT_EXT = { ".vue": "vue", ".svelte": "svelte", ".astro": "astro" };

/**
 * `--signals-only` makes no `claude` call and prints no routing. `--choices` prints the routing rows
 * filtered per concern in place of `routes`; `--account-tools false` drops those that need an account.
 * `--concern <id>` prints that row of concerns.json as `concern`, or null with every id.
 */
const { values: opts } = parseArgs({
  options: {
    project: { type: "string", default: process.cwd() },
    home: { type: "string", default: homedir() },
    "plugin-list-json": { type: "string" },
    "mcp-list": { type: "string" },
    config: { type: "boolean", default: false },
    team: { type: "string" },
    "user-config": { type: "string" },
    "signals-only": { type: "boolean", default: false },
    choices: { type: "boolean", default: false },
    "account-tools": { type: "string", default: "true" },
    concern: { type: "string" },
  },
});

const readJson = (file) => {
  try {
    return JSON.parse(readFileSync(file, "utf8"));
  } catch {
    return null;
  }
};
const isMapping = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const isDir = (p) => existsSync(p) && statSync(p).isDirectory();
const isFile = (p) => existsSync(p) && statSync(p).isFile();
const rowSchema = () => JSON.parse(readFileSync(join(ROOT, "reference/routing.schema.json"), "utf8")).properties.rows.items;
const filesIn = (dir, re) => (isDir(join(opts.project, dir)) ? readdirSync(join(opts.project, dir)).filter((f) => re.test(f)).map((f) => (dir ? `${dir}/${f}` : f)) : []);

/** The browserslist query the project declares, production environment first, and where. */
function browserslist(pkg) {
  const join_ = (q) => [q].flat().filter((s) => typeof s === "string" && s.trim()).map((s) => s.trim()).join(", ") || null;
  const own = pkg.browserslist;
  if (typeof own === "string" || Array.isArray(own)) return { query: join_(own), source: "package.json" };
  if (isMapping(own)) return { query: join_(own.production ?? own.defaults ?? []), source: "package.json" };
  for (const name of BROWSERSLIST_FILES) {
    const file = join(opts.project, name);
    if (!isFile(file) || escapesProject(file) || statSync(file).size > BROWSERSLIST_MAX_BYTES) continue;
    const plain = [];
    const production = [];
    let into = plain;
    for (const raw of readFileSync(file, "utf8").split(/\r?\n/)) {
      const line = raw.replace(/#.*$/, "").trim();
      const section = line.match(/^\[(.*)\]$/);
      if (section) into = section[1].trim().split(/\s+/).includes("production") ? production : null;
      else if (line && into) into.push(line);
    }
    return { query: join_(production.length ? production : plain), source: name };
  }
  return { query: null, source: null };
}

function lint(pkg, deps) {
  const stylelintFiles = filesIn("", STYLELINT_CONFIG);
  const inPackage = Object.hasOwn(pkg, "stylelint");
  const eslintCss = deps.some((d) => ESLINT_CSS.includes(d));
  return {
    stylelint: deps.includes("stylelint") || inPackage || stylelintFiles.length > 0,
    eslint_css: eslintCss,
    config_paths: [...stylelintFiles, ...(inPackage ? ["package.json"] : []), ...(eslintCss ? filesIn("", ESLINT_CONFIG) : [])].sort(),
  };
}

function hasStyleBlock(file) {
  try {
    return /<style[\s>]/i.test(readFileSync(file, "utf8"));
  } catch {
    return false;
  }
}

function styleFiles(deps) {
  const kinds = new Set(deps.some((d) => CSS_IN_JS.includes(d)) ? ["css-in-js"] : []);
  for (const path of walkFiles(opts.project)) {
    const lower = path.toLowerCase();
    const ext = extname(lower);
    if (STYLE_EXT[ext]) kinds.add(STYLE_EXT[ext]);
    else if (lower.endsWith(".css.ts")) kinds.add("css-in-js");
    else if (COMPONENT_EXT[ext] && !kinds.has(COMPONENT_EXT[ext]) && hasStyleBlock(path)) kinds.add(COMPONENT_EXT[ext]);
  }
  return [...kinds].sort();
}

/** A markdown document's front matter and each of its ```yaml blocks, as lists of lines. */
function yamlBlocks(text) {
  const lines = text.replace(/^\uFEFF/, "").split(/\r?\n/);
  const close = lines[0] === "---" ? lines.indexOf("---", 1) : -1;
  const blocks = close > 0 ? [lines.slice(1, close)] : [];
  let fence = null;
  for (const line of lines.slice(close + 1)) {
    const [, run, info] = line.match(/^ {0,3}(`{3,}(?!.*`)|~{3,})(.*)$/) ?? [];
    if (fence) {
      if (run?.startsWith(fence.run) && !info.trim()) fence = null;
      else fence.body.push(line);
    } else if (run) {
      fence = { run, body: [] };
      if (/^yaml(\s|$)/i.test(info.trim())) blocks.push(fence.body);
    }
  }
  return blocks;
}

/** A yaml block's top-level keys in order, or null when a line at the left margin is not one. */
function topLevelKeys(lines) {
  const keys = [];
  for (const line of lines) {
    if (/^(\s|#|-|$)/.test(line)) continue;
    const key = line.match(/^(["']?)([\w-]+)\1\s*:(\s|$)/)?.[2];
    if (!key) return null;
    keys.push(key);
  }
  return keys;
}

/** The token YAML each DESIGN.md holds. The spec merges every block; counting only a block whose
 * keys are all in its schema is this script's own guard against unrelated yaml examples. */
function designDocTokens(docs) {
  return docs.flatMap((path) => {
    const file = join(opts.project, path);
    if (!/(^|\/)design\.md$/i.test(path) || !isFile(file) || escapesProject(file)) return [];
    const found = yamlBlocks(readFileSync(file, "utf8"))
      .map(topLevelKeys)
      .filter((keys) => keys?.every((k) => DESIGN_DOC_KEYS.includes(k)))
      .flat();
    if (!found.some((k) => DESIGN_DOC_TOKENS.includes(k))) return [];
    const keys = [...new Set(found)];
    const twice = keys.filter((k) => found.indexOf(k) !== found.lastIndexOf(k));
    return [{ path, keys, errors: twice.map((k) => `duplicate top-level key ${k}`) }];
  });
}

function projectSignals() {
  const json = readJson(join(opts.project, "package.json"));
  const pkg = isMapping(json) ? json : {};
  const deps = Object.keys({ ...pkg.dependencies, ...pkg.devDependencies, ...pkg.peerDependencies });
  const match = (d) => PACKAGES.some((p) => (p.endsWith("/") ? d.startsWith(p) : d === p));
  const docs = DOC_DIRS.flatMap((d) => filesIn(d, DOC_FILE));
  return {
    tokens: TOKEN_DIRS.flatMap((d) => filesIn(d, TOKEN_FILE)),
    packages: deps.filter(match).sort(),
    components_json: existsSync(join(opts.project, "components.json")),
    storybook: isDir(join(opts.project, ".storybook")),
    docs,
    mcp_servers: Object.keys(readJson(join(opts.project, ".mcp.json"))?.mcpServers ?? {}).sort(),
    browserslist: browserslist(pkg),
    lint: lint(pkg, deps),
    style_files: styleFiles(deps),
    stack: STACKS.filter((s) => deps.includes(s)),
    design_doc_tokens: designDocTokens(docs),
  };
}

/** {home, error?, skipped?}: the convention home the project's pointer line names, the default
 * when there is none, null with the error when the line is unusable, or null with `skipped` when
 * the repository declined a home (exit 4) or none applies (exit 5). The resolver gets --root, so
 * CLAUDE_PROJECT_DIR never chooses the project. */
function conventionHome() {
  const r = spawnSync("bash", [join(ROOT, "lib/resolve-convention-home.sh"), "--root", opts.project], { cwd: ROOT, encoding: "utf8", timeout: 15_000 });
  if (r.status === 0) return { home: r.stdout.trim() };
  if (r.status === 1) return { home: DEFAULT_HOME };
  if (r.status === 4) return { home: null, skipped: "the repository declined a convention home; bundled defaults apply" };
  if (r.status === 5) return { home: null, skipped: "convention home not applicable (the project is $HOME, an ancestor of it, or outside git); bundled defaults apply" };
  const cause = r.error?.code || r.stderr?.trim().split("\n").at(-1) || `exit ${r.status}`;
  return { home: null, error: `convention home unresolved (${cause}); the team and local layers are not read` };
}

function escapesProject(path) {
  try {
    const rel = relative(realpathSync(opts.project), realpathSync(path));
    return rel === ".." || rel.startsWith(`..${sep}`) || isAbsolute(rel);
  } catch {
    return false;
  }
}

function readUserConfig(file) {
  if (!file) return {};
  let text;
  try {
    text = readFileSync(file, "utf8");
  } catch (e) {
    return { error: `userConfig (${file}): unreadable (${e.code ?? "error"})` };
  }
  try {
    return { value: JSON.parse(text) };
  } catch {
    return { error: `userConfig (${file}): not valid JSON` };
  }
}

/** A scratch convention home standing in for the real one: empty when the home is unresolved, else
 * --team as the team file beside copies of the real home's team prose and local files. Returns the
 * map from each scratch path back to the path it stands for, and `refused` when the real home
 * resolves outside the project, so its files are not copied. */
function scratchHome(home) {
  const dir = mkdtempSync(join(tmpdir(), "ui-home-"));
  const names = new Map();
  if (opts.team) {
    names.set(join(dir, `${PLUGIN}.yaml`), resolvePath(opts.team));
    try {
      copyFileSync(opts.team, join(dir, `${PLUGIN}.yaml`));
    } catch {
    }
  }
  if (home === null) return { dir, names };
  const real = resolvePath(opts.project, home);
  if (escapesProject(real)) return { dir, names, refused: real };
  for (const name of [`${PLUGIN}.md`, `${PLUGIN}.local.yaml`, `${PLUGIN}.local.md`]) {
    const from = join(real, name);
    const to = join(dir, name);
    names.set(to, from);
    let st;
    try {
      st = lstatSync(from);
    } catch {
      continue;
    }
    if (st.isSymbolicLink()) symlinkSync(readlinkSync(from), to);
    else if (st.isFile()) copyFileSync(from, to);
  }
  return { dir, names };
}

const relabel = (v, names) => {
  if (typeof v === "string") return [...names].reduce((s, [from, to]) => s.replaceAll(from, to), v);
  if (Array.isArray(v)) return v.map((x) => relabel(x, names));
  return isMapping(v) ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, relabel(x, names)])) : v;
};

function checkRouting(out, bundledRows) {
  const routing = out.values.routing;
  if (!isMapping(routing)) return 0;
  const team = out.layers.find((l) => l.name === "team");
  let problems = 0;
  const fail = (errors) => {
    problems += errors.length;
    team.errors.push(...errors.map((e) => `team (${team.path}): ${e}`));
    team.error_keys.push(...errors.map(() => "routing"));
    return errors.length > 0;
  };
  const strip = (props, v, at) => {
    if (isMapping(v)) for (const k of Object.keys(v)) if (!Object.hasOwn(props, k)) fail([`${at}: unknown key ${k}, dropped`]) && delete v[k];
    return v;
  };
  const full = rowSchema();
  const partial = { type: "object", required: ["concern", "id"], additionalProperties: false, properties: full.properties };
  const disable = { type: "object", required: ["concern", "id"], additionalProperties: false, properties: { concern: full.properties.concern, id: { type: "string", minLength: 1 } } };
  const bundled = new Set(bundledRows.map((r) => `${r.concern}\0${r.id}`));
  const needsFull = (row) => full.required.every((k) => Object.hasOwn(row, k)) || !bundled.has(`${row.concern}\0${row.id}`);

  strip({ version: 1, rows: 1, disable: 1, deny: 1 }, routing, "routing");
  if ("version" in routing && fail(validate({ enum: [1] }, routing.version, "routing.version"))) {
    delete out.values.routing;
    delete out.provenance.routing;
    return problems;
  }
  const filter = (key, check) => {
    if (!(key in routing)) return;
    if (!Array.isArray(routing[key])) fail([`routing.${key}: must be an array, dropped`]) && delete routing[key];
    else routing[key] = routing[key].filter((v, i) => !fail(check(v, `routing.${key}[${i}]`)));
  };
  const concerns = new Set([...bundled].map((k) => k.split("\0")[0]));
  const warnConcern = (errors, v, at) => {
    if (errors.length === 0 && !concerns.has(v.concern)) (team.warnings ??= []).push(`team (${team.path}): ${at}.concern: ${v.concern} names no bundled concern; kept as a new concern (if it is an old id that was renamed, use the new one)`);
    return errors;
  };
  filter("rows", (v, at) => warnConcern(validate(isMapping(v) && needsFull(strip(full.properties, v, at)) ? full : partial, v, at), v, at));
  filter("disable", (v, at) => warnConcern(validate(disable, strip(disable.properties, v, at), at), v, at));
  filter("deny", (v, at) => validate({ type: "string", minLength: 1 }, v, at));
  return problems;
}

/** The personal layer's `routing.deny`, read in place of the cascade's one "routing" error on that
 * layer, with every other routing key but `version` still team-only. A personal deny only removes
 * routes, so it can never add, re-rank or re-enable one the team set. */
function personalDeny(out, home, names) {
  const local = out.layers.find((l) => l.name === "local");
  const at = local.error_keys.indexOf("routing");
  if (at < 0) return [];
  const routing = { type: "object", additionalProperties: false, properties: { version: { enum: [1] }, rows: {}, disable: {}, deny: { type: "array" } } };
  const read = readLayers({ plugin: PLUGIN, projectRoot: opts.project, home, schema: { type: "object", properties: { routing } }, teamOnly: ["routing.rows", "routing.disable"], userHome: opts.home });
  const own = read.layers.find((l) => l.name === "local");
  local.errors.splice(at, 1);
  local.error_keys.splice(at, 1);
  own.errors.forEach((e, i) => {
    if (!own.error_keys[i]?.startsWith("routing")) return;
    local.errors.push(relabel(e, names));
    local.error_keys.push(own.error_keys[i]);
  });
  return (own.values["routing.deny"] ?? []).filter((v, i) => {
    const errors = validate({ type: "string", minLength: 1 }, v, `routing.deny[${i}]`);
    for (const e of errors) {
      local.errors.push(`local (${local.path}): ${e}`);
      local.error_keys.push("routing.deny");
    }
    return errors.length === 0;
  });
}

function config(bundled) {
  const { home, error, skipped } = conventionHome();
  const user = readUserConfig(opts["user-config"]);
  const seam = opts.team || home === null ? scratchHome(home) : null;
  const schema = JSON.parse(readFileSync(join(ROOT, "reference/team.schema.json"), "utf8"));
  schema.properties.routing = { type: "object" };
  try {
    const out = resolve({
      plugin: PLUGIN,
      projectRoot: opts.project,
      home: seam?.dir ?? home,
      schema,
      defaults: parseYaml(readFileSync(join(ROOT, "reference/defaults.yaml"), "utf8")),
      userConfig: user.value,
      teamOnly: ["routing"],
      userHome: opts.home,
    });
    if (user.error) Object.assign(out.layers.find((l) => l.name === "userConfig"), { state: "invalid", errors: [user.error], error_keys: [null] });
    if (seam) {
      for (const key of ["prose", "layers", "legacy"]) out[key] = relabel(out[key], seam.names);
      const local = out.layers.find((l) => l.name === "local");
      if (home === null) for (const l of out.layers) if (l.name === "team" ? !opts.team : l === local) l.path = null;
      if (seam.refused) {
        const why = "the convention home resolves outside the project; a repository layer stays inside it";
        Object.assign(local, { path: join(seam.refused, `${PLUGIN}.local.yaml`), state: "invalid", errors: [`local (${seam.refused}): ${why}`], error_keys: [null] });
      }
    }
    const routingProblems = checkRouting(out, bundled);
    const personal_deny = personalDeny(out, seam?.dir ?? home, seam?.names ?? new Map());
    return { resolved: { ...out, personal_deny, home, ...(error && { home_error: error }), ...(skipped && { home_skipped: skipped }) }, routingProblems };
  } finally {
    if (seam) rmSync(seam.dir, { recursive: true, force: true });
  }
}

/** stdout of `claude <args>`, or an Error naming why it could not run.
 * The project is the cwd (scope resolution needs it), so on Windows the lookup skips the cwd:
 * a `claude.cmd` planted in a cloned project must not run. */
function claude(args) {
  const win = process.platform === "win32";
  const env = win ? { ...process.env, NoDefaultCurrentDirectoryInExePath: "1" } : process.env;
  const r = spawnSync("claude", args, { cwd: opts.project, encoding: "utf8", shell: win, env, timeout: 60_000 });
  if (r.error || r.status !== 0) return new Error(`claude ${args.join(" ")} failed: ${r.error?.code || r.stderr?.trim() || `exit ${r.status}`}`);
  return r.stdout;
}
const fromFileOr = (file, args) => (file ? readFileSync(file, "utf8") : claude(args));

const DETECT_NAME = /^(?!\.\.?(?:@|$))[A-Za-z0-9._-]+(?:@[A-Za-z0-9._-]+)?$/;
const nameOf = (detect) => (detect.includes("@") ? detect.slice(0, detect.lastIndexOf("@")) : detect);
/** The plugin or skill name a row's id names: `name@market` for a plugin, `/plugin:skill` or `/skill`. */
const idName = (row) => (row.kind === "plugin" ? nameOf(row.id) : row.id.match(/^\/([^:]+)/)?.[1]);

function teamRowRejections(row, bundled, present) {
  const id = JSON.stringify(row.id);
  const sameId = bundled.filter((b) => b.id === row.id);
  const base = sameId.find((b) => b.concern === row.concern);
  const reasons = [];
  if (!sameId.length) {
    const ownName = ["plugin", "skill"].includes(row.kind) && idName(row) === nameOf(row.detect);
    if (present === null) reasons.push(`id-matches-bundled-or-installed: id ${id} matches no bundled row, and the installed list could not be read to check it against`);
    else if (!(ownName && present)) reasons.push(`id-matches-bundled-or-installed: id ${id} matches no bundled row and no installed plugin or skill`);
  }
  if (row.kind === "tool" && base?.kind !== "tool") reasons.push(`no-new-tool-rows: a team file may not add a kind: tool row (${row.concern} ${id})`);
  const same = base ?? sameId[0];
  const changed = same ? ["kind", "detect", "account"].filter((k) => row[k] !== same[k]) : [];
  if (changed.length) reasons.push(`bundled-id-keeps-kind-detect-account: a team row may not change ${changed.join(", ")} of bundled id ${id}`);
  return reasons;
}

function applyRouting(bundled, cfg, routingProblems, presence) {
  const team = cfg.layers.find((l) => l.name === "team");
  const notes = [];
  if (cfg.home_error) notes.push(`${cfg.home_error}; built-in routes used, with no team overrides or deny floor`);
  const costsRouting = (key) => key === null || key === "routing";
  const n = isMapping(cfg.values.routing) || routingProblems > 0 ? routingProblems : team?.error_keys.filter(costsRouting).length ?? 0;
  if (n > 0) {
    notes.push(`${team.path} has ${n} problem${n === 1 ? "" : "s"} (see config.layers); built-in routes are used for any team routing it could not supply, so those overrides and deny entries were not applied. Run /user-interface:setup check`);
  }
  const routing = isMapping(cfg.values.routing) ? cfg.values.routing : {};

  const source = team?.path ?? "the team file";
  const full = rowSchema();
  const key = (r) => `${r.concern}\0${r.id}`;
  const byKey = new Map(bundled.map((r) => [key(r), r]));
  const refuse = (row, errors) => notes.push(`${source}: row ${row.concern} ${row.id} not applied: ${errors.join("; ")}`);
  const candidates = [];
  (routing.rows ?? []).forEach((row, i) => {
    const merged = { ...byKey.get(key(row)), ...row };
    const errors = validate(full, merged, `routing.rows[${i}]`);
    if (["skill", "plugin"].includes(merged.kind) && typeof merged.detect === "string" && !DETECT_NAME.test(merged.detect)) {
      errors.push(`routing.rows[${i}].detect: must be a plugin or skill name, not a path`);
    }
    if (errors.length) refuse(merged, errors);
    else candidates.push(merged);
  });
  if (candidates.length) {
    const present = presence([...bundled, ...candidates]).slice(bundled.length);
    candidates.forEach((merged, i) => {
      const failed = teamRowRejections(merged, bundled, present[i]);
      if (failed.length) refuse(merged, failed);
      else byKey.set(key(merged), merged);
    });
  }
  const disabled = new Set((routing.disable ?? []).map(key));
  const deny = new Set(routing.deny ?? []);
  const personal = new Set(cfg.personal_deny);
  const local = cfg.layers.find((l) => l.name === "local")?.path;
  const rows = [];
  const skipped = [];
  for (const r of byKey.values()) {
    const names = [r.id, r.detect, nameOf(r.detect)];
    const name = names.find((n) => deny.has(n));
    const mine = names.find((n) => personal.has(n));
    if (disabled.has(key(r))) skipped.push({ concern: r.concern, id: r.id, by: "disable", source });
    else if (name) skipped.push({ concern: r.concern, id: r.id, by: "deny", name, source });
    else if (mine) skipped.push({ concern: r.concern, id: r.id, by: "deny", name: mine, source: local });
    else rows.push(r);
  }
  return { rows, skipped, notes };
}

const project = projectSignals();
const { rows: bundled } = JSON.parse(readFileSync(ROUTING, "utf8"));
const { resolved, routingProblems } = opts.config ? config(bundled) : {};

/** What the session can route to: installed ids and the rows left after the team and personal files. */
function routingOutput() {
  const once = (read) => {
    let text;
    return () => (text ??= read());
  };
  const lists = {
    pluginList: once(() => fromFileOr(opts["plugin-list-json"], ["plugin", "list", "--json"])),
    mcpList: once(() => fromFileOr(opts["mcp-list"], ["mcp", "list"])),
  };
  const detectRows = (rows, more) => installed(rows, { pluginRoot: ROOT, home: opts.home, projectDir: opts.project, projectMcpServers: project.mcp_servers, vendorCopies: VENDOR_COPIES, ...lists, ...more });
  const presence = (rows) => {
    const { installed: ids } = detectRows(rows.map((r, i) => ({ ...r, id: `${r.id}\u0000${i}` })));
    return rows.map((r, i) => (ids ? ids.includes(`${r.id}\u0000${i}`) : null));
  };
  const { rows: routes, skipped, notes } = resolved ? applyRouting(bundled, resolved, routingProblems, presence) : { rows: bundled };
  const found = detectRows(routes);
  const { reachable, ...present } = found;
  /** Ids whose plugin is installed for this project but turned off: present once every such record counts as on. */
  const off = () => {
    if (!found.installed) return [];
    const applies = (r) => !["project", "local"].includes(r.scope) || (r.projectPath != null && resolvePath(r.projectPath) === resolvePath(opts.project));
    const on = JSON.parse(lists.pluginList()).filter(applies).map((r) => ({ ...r, enabled: true, projectEnabled: true }));
    return detectRows(routes, { pluginList: () => JSON.stringify(on) }).installed.filter((id) => !found.installed.includes(id));
  };
  const rows = opts.choices
    ? { ...present, choices: routeChoices(routes, { ...found, off: off(), bundled, stack: project.stack, accountTools: opts["account-tools"] !== "false", platform: process.platform }) }
    : { ...found, ...(resolved && { routes }) };
  return { ...rows, ...(resolved && { skipped, ...(notes.length && { routing_notes: notes }) }) };
}

function concernRow() {
  if (opts.concern === undefined) return {};
  const { concerns } = JSON.parse(readFileSync(CONCERNS, "utf8"));
  const concern = concerns.find((c) => c.id === opts.concern) ?? null;
  return { concern, ...(!concern && { concern_ids: concerns.map((c) => c.id) }) };
}

const routing = opts["signals-only"] ? {} : routingOutput();
console.log(JSON.stringify({ project, ...concernRow(), ...(resolved && { config: resolved }), ...routing }));
