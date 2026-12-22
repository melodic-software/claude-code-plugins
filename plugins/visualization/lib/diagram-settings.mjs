#!/usr/bin/env node
/**
 * Resolves one of the plugin's three per-key settings and prints `<key>: <value> (<layer>)`, after one
 * line per problem found. Exit 0 always prints a value; exit 2 is a usage error.
 *
 *   node diagram-settings.mjs <hosted_canvas|diagram_target|native_suggestions> --option <user_config value>
 *
 * hosted_canvas: `deny` from any layer wins, and the team file is read from the default branch too, so
 * a branch cannot drop the team's `deny`. A file or a default-branch read that fails counts as `deny`.
 * diagram_target: the later layer wins; an invalid value drops only its own layer.
 * native_suggestions: the highest layer that sets it decides; an invalid value there means `on`.
 */
import { spawnSync } from "node:child_process";
import { readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, isAbsolute, join, relative } from "node:path";
import { fileURLToPath } from "node:url";
import { readLayers } from "./config-cascade.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const PLUGIN = "visualization";
const TEAM_FILE = `docs/conventions/${PLUGIN}.yaml`;
const SCHEMA = JSON.parse(readFileSync(join(HERE, `../schemas/${PLUGIN}.schema.json`), "utf8"));
const KEYS = ["hosted_canvas", "diagram_target", "native_suggestions"];

const git = (cwd, ...args) => {
  const r = spawnSync("git", ["-C", cwd, ...args], { encoding: "utf8" });
  return r.status === 0 ? r.stdout.trim() : null;
};

/** The repository root whose files count, or null outside a work tree, at $HOME or above it. */
function projectRoot() {
  const root = process.env.CLAUDE_PROJECT_DIR || git(process.cwd(), "rev-parse", "--show-toplevel");
  if (!root || git(root, "rev-parse", "--is-inside-work-tree") !== "true") return null;
  const fromRoot = relative(realpathSync(root), realpathSync(homedir()));
  const homeInside = fromRoot === "" || (!/^\.\.([\\/]|$)/.test(fromRoot) && !isAbsolute(fromRoot));
  return homeInside ? null : root;
}

/** The team file at origin's default branch: {text} (null when absent there), or {failed: the step}. */
function committedTeamFile(root) {
  const symref = git(root, "ls-remote", "--symref", "origin", "HEAD");
  if (symref === null) return { failed: "git ls-remote --symref origin HEAD did not answer" };
  const branch = /^ref: refs\/heads\/(\S+)\tHEAD$/m.exec(symref)?.[1];
  if (!branch) return { failed: "origin names no default branch" };
  const ref = `refs/remotes/origin/${branch}`;
  git(root, "fetch", "--quiet", "origin", `+refs/heads/${branch}:${ref}`);
  const sha = git(root, "rev-parse", "--verify", "--quiet", "--end-of-options", `${ref}^{commit}`);
  if (!sha) return { failed: `origin/${branch} has not been fetched` };
  const listed = git(root, "ls-tree", "--full-tree", "--name-only", sha, "--", TEAM_FILE);
  if (!listed) return listed === "" ? { text: null } : { failed: `commit ${sha} could not be read` };
  const text = git(root, "show", `${sha}:${TEAM_FILE}`);
  return text === null ? { failed: `${TEAM_FILE} could not be read at commit ${sha}` } : { text };
}

/** Lowest layer first: {source, value} when it sets `key`, {source, invalid} when its value or file is bad. */
function read(key, option, root, team) {
  const { layers } = readLayers({ plugin: PLUGIN, projectRoot: root, schema: SCHEMA, userConfig: { [key]: option }, team });
  const sources = { userConfig: `the ${key} option`, team: team?.path ?? TEAM_FILE, local: `docs/conventions/${PLUGIN}.local.yaml` };
  return layers.map((layer) => {
    const at = layer.error_keys.findIndex((k) => k === null || k === key);
    const invalid = at < 0 ? null : { message: layer.errors[at], file: layer.error_keys[at] === null };
    return { source: sources[layer.name], value: layer.values[key], invalid };
  });
}

const problems = (layers) => layers.filter((l) => l.invalid).map((l) => l.invalid.message);
const shown = (key, { value, source }) => `${key}: ${value} (${source})`;

function hostedCanvas(key, option, root) {
  const layers = read(key, option, root);
  const denied = (list) => list.find((l) => l.value === "deny") ?? list.filter((l) => l.invalid?.file).map((l) => ({ value: "deny", source: `${l.source} could not be read` }))[0];
  let found = denied(layers);
  if (!found && root) {
    const committed = committedTeamFile(root);
    if (committed.failed) found = { value: "deny", source: `default-branch read failed: ${committed.failed}` };
    else {
      const team = read(key, option, root, { path: `${TEAM_FILE} on the default branch`, text: committed.text })[1];
      layers.push(team);
      found = denied([team]);
    }
  }
  return [...problems(layers), shown(key, found ?? layers.find((l) => l.value) ?? { value: "allow", source: "plugin default" })];
}

function laterLayerWins(key, option, root) {
  const layers = read(key, option, root);
  return [...problems(layers), shown(key, layers.findLast((l) => l.value) ?? { value: "auto", source: "plugin default" })];
}

function highestSetLayer(key, option, root) {
  const top = read(key, option, root).findLast((l) => l.value || l.invalid);
  if (top?.invalid) return [top.invalid.message, shown(key, { value: "on", source: `${top.source} is not valid` })];
  return [shown(key, top ?? { value: "on", source: "plugin default" })];
}

const [key, flag, option = "", ...rest] = process.argv.slice(2);
if (!KEYS.includes(key) || (flag !== undefined && flag !== "--option") || rest.length) {
  process.stderr.write(`usage: diagram-settings.mjs <${KEYS.join("|")}> --option <user_config value>\n`);
  process.exit(2);
}
const rule = { hosted_canvas: hostedCanvas, diagram_target: laterLayerWins, native_suggestions: highestSetLayer }[key];
process.stdout.write(`${rule(key, option, projectRoot()).join("\n")}\n`);
