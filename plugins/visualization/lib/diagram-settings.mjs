#!/usr/bin/env node
/**
 * Resolves `hosted_canvas` and prints `hosted_canvas: <value> (<layer>)`, after one line per problem
 * found. Exit 0 always prints a value; exit 2 is a usage error.
 *
 *   node diagram-settings.mjs hosted_canvas --option <user_config value>
 *
 * `deny` from any layer wins, and the team file is read from the default branch too, so a branch cannot
 * drop the team's `deny`. A file or a default-branch read that fails counts as `deny`.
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
const KEY = "hosted_canvas";

const runGit = (cwd, args) => spawnSync("git", ["-C", cwd, ...args], { encoding: "utf8", timeout: 60_000, env: { ...process.env, LC_ALL: "C", GIT_TERMINAL_PROMPT: "0" } });
const git = (cwd, ...args) => {
  const r = runGit(cwd, args);
  return r.status === 0 ? r.stdout.trim() : null;
};

/** {root}: the repository whose files count, null outside a work tree, at $HOME or above it.
 * {root: null, failed}: git could not tell, so a repository's settings may exist unread. */
function project() {
  const start = process.env.CLAUDE_PROJECT_DIR || process.cwd();
  const inside = runGit(start, ["rev-parse", "--is-inside-work-tree"]);
  if (inside.status !== 0) {
    const outside = /not a git repository \(or any/.test(inside.stderr ?? "");
    return outside ? { root: null } : { root: null, failed: inside.error?.code ?? inside.stderr.trim().split("\n")[0] };
  }
  if (inside.stdout.trim() !== "true") return { root: null };
  const root = process.env.CLAUDE_PROJECT_DIR || git(start, "rev-parse", "--show-toplevel");
  const toHome = relative(realpathSync(root), realpathSync(homedir()));
  const homeInside = toHome === "" || (!/^\.\.([\\/]|$)/.test(toHome) && !isAbsolute(toHome));
  return { root: homeInside ? null : root };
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

/** Lowest layer first: {source, value} when it sets the key, {source, invalid} when its value or file is bad. */
function read(option, root, team) {
  const { layers } = readLayers({ plugin: PLUGIN, projectRoot: root, schema: SCHEMA, userConfig: { [KEY]: option }, team });
  const sources = { userConfig: `the ${KEY} option`, team: team?.path ?? TEAM_FILE, local: `docs/conventions/${PLUGIN}.local.yaml` };
  return layers.map((layer) => {
    const at = layer.error_keys.findIndex((k) => k === null || k === KEY);
    const invalid = at < 0 ? null : { message: layer.errors[at], file: layer.error_keys[at] === null };
    return { source: sources[layer.name], value: layer.values[KEY], invalid };
  });
}

const problems = (layers) => layers.filter((l) => l.invalid).map((l) => l.invalid.message);
const shown = ({ value, source }) => `${KEY}: ${value} (${source})`;

function hostedCanvas(option, { root, failed }) {
  const layers = read(option, root);
  const denied = (list) => list.find((l) => l.value === "deny") ?? list.filter((l) => l.invalid?.file).map((l) => ({ value: "deny", source: `${l.source} could not be read` }))[0];
  let found = denied(layers);
  if (!found && failed) found = { value: "deny", source: `git could not read the repository: ${failed}` };
  if (!found && root) {
    const committed = committedTeamFile(root);
    if (committed.failed) found = { value: "deny", source: `default-branch read failed: ${committed.failed}` };
    else {
      const team = read(option, root, { path: `${TEAM_FILE} on the default branch`, text: committed.text })[1];
      layers.push(team);
      found = denied([team]);
    }
  }
  return [...problems(layers), shown(found ?? layers.find((l) => l.value) ?? { value: "allow", source: "plugin default" })];
}

const [key, flag, option = "", ...rest] = process.argv.slice(2);
if (key !== KEY || (flag !== undefined && flag !== "--option") || rest.length) {
  process.stderr.write(`usage: diagram-settings.mjs ${KEY} --option <user_config value>\n`);
  process.exit(2);
}
process.stdout.write(`${hostedCanvas(option, project()).join("\n")}\n`);
