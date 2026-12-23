#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { lstatSync, readFileSync, realpathSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, relative, resolve, sep, isAbsolute } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const PLUGIN = join(dirname(fileURLToPath(import.meta.url)), "..");
const APPLY = join(PLUGIN, "skills", "setup", "scripts", "setup-apply.mjs");
const HOME_RESOLVER = join(PLUGIN, "lib", "resolve-convention-home.sh");
const DEFAULT_HOME = "docs/conventions";
const TIERS = ["CRITICAL", "IMPORTANT", "SUGGESTION"];
const oneOf = (...values) => (value) => values.includes(value);
const KEYS = {
  fanout_diversity: { initial: "lens", valid: oneOf("lens", "model", "codex") },
  fanout_act_on_cap: { initial: "2", valid: (value) => /^[1-9][0-9]*$/.test(value) },
  reproduce_findings: { initial: "off", valid: oneOf("off", "label", "require") },
  reproduce_findings_floor: { initial: "IMPORTANT", valid: oneOf(...TIERS), everyRowOnInvalid: true },
};
const USAGE = `Resolve review settings by reference/config.md "Resolution" and print one line per key.
Usage: review-settings.mjs --base <rev> [--root <dir>]
         --option <key>=<user option> [--option <key>=<user option> ...]
  --option  a key to resolve (${Object.keys(KEYS).join(", ")}) and the user's option for it;
            empty or an unexpanded \${user_config.<key>} means unset
  --base    the review diff base; the repository file is skipped when the change since it edits
            that file, changes how git checks it out, or moves the convention home it is read from
Exit: 0 resolved, invalid and skipped layers named; 2 usage.
`;

/** One key over its layers: {value, from, note}. Each layer is {name} and value, invalid, dropped (whole file) or none. */
function resolveKey(key, layers) {
  const { initial, everyRowOnInvalid } = KEYS[key];
  const last = layers.filter((layer) => layer.dropped || layer.value !== undefined || layer.invalid !== undefined).at(-1);
  if (last?.value !== undefined) return { value: last.value, from: last.name };
  const bad = layers.filter((layer) => layer.invalid !== undefined).at(-1);
  if (bad && everyRowOnInvalid) return { value: bad.invalid, from: bad.name, note: "every row attempted" };
  return { value: initial, from: "default" };
}

function usage(message) {
  process.stderr.write(`review-settings: ${message}\n${USAGE}`);
  process.exit(2);
}

function parseArgs(argv) {
  const opts = { options: [], root: null, base: null };
  for (let i = 0; i < argv.length; i++) {
    const flag = argv[i];
    if (!["--option", "--root", "--base"].includes(flag)) usage(`unknown argument ${JSON.stringify(flag)}`);
    if (++i >= argv.length) usage(`${flag} needs a value`);
    if (flag !== "--option") {
      opts[flag.slice(2)] = argv[i];
      continue;
    }
    const at = argv[i].indexOf("=");
    const key = argv[i].slice(0, at);
    if (at < 1 || !Object.hasOwn(KEYS, key)) usage(`--option ${JSON.stringify(argv[i])} names no key`);
    opts.options.push([key, argv[i].slice(at + 1).trim()]);
  }
  if (opts.options.length === 0) usage("at least one --option is needed");
  if (opts.base === null) usage("--base is needed");
  return opts;
}

const contains = (parent, child) => {
  const path = relative(parent, child);
  return path === "" || (!isAbsolute(path) && path !== ".." && !path.startsWith(`..${sep}`));
};

const realOr = (path) => {
  try {
    return realpathSync(path);
  } catch {
    return path;
  }
};

/** Run the convention-home resolver: {home, bound}, home null when the binding is broken, or {} when it did not run. */
function resolveHome(args, input) {
  const { status, stdout, stderr } = spawnSync("bash", [HOME_RESOLVER, ...args], { encoding: "utf8", input, timeout: 60000 });
  if (status === 0) return { home: stdout.trim(), bound: true, stderr };
  if (status === 3) return { home: null, stderr };
  return [1, 4, 5].includes(status) ? { home: DEFAULT_HOME, stderr } : {};
}

/**
 * The convention home at the base, as resolveHome returns it. The text goes through stdin because the resolver's --ref
 * ignores a linked AGENTS.md, which it follows in the working tree, and takes no SHA-256 commit id.
 */
function homeAtBase(git, sha, prefix) {
  for (const file of ["AGENTS.md", "CLAUDE.md"]) {
    const { status, stdout } = git.with({ input: `${sha}:${prefix}${file}\n` }, "cat-file", "--batch", "--follow-symlinks");
    if (status !== 0 || stdout.startsWith("symlink ")) return {};
    const blob = /^[0-9a-f]+ blob [0-9]+\n/.exec(stdout);
    if (!blob) continue;
    const found = resolveHome(["-", "--explain"], stdout.slice(blob[0].length));
    if (found.home === undefined) return {};
    if (/^AGENTS\.md: none$/m.test(found.stderr)) continue;
    const missing = found.bound && git("cat-file", "-t", `${sha}:${prefix}${found.home}`).stdout.trim() !== "tree";
    return missing ? { home: null } : found;
  }
  return { home: DEFAULT_HOME };
}

/** What is at `path`, or undefined when nothing is, a plain file in place of a parent directory included. */
function statOrNone(path) {
  try {
    return lstatSync(path);
  } catch (error) {
    if (error.code === "ENOENT" || error.code === "ENOTDIR") return undefined;
    throw error;
  }
}

/**
 * Whether the reader may load `file`: "same" as at the base, "absent" from both, or {skipped} when the change brought it.
 * The base is asked for the file because a diff does not name a file inside a new submodule. The bytes are compared too,
 * because the reader loads them and a .gitattributes edit changes them with no diff of the file.
 */
function sinceBase(git, { sha, home, baseHome, file, name }) {
  if (home === undefined) return { skipped: "the convention home could not be read" };
  if (baseHome === undefined) return { skipped: "the convention home at the review base could not be read" };
  if (home !== baseHome) return { skipped: "the convention home differs from the one at the review base" };
  if (home === null) return "same";
  const path = join(git.root, file);
  const edited = { skipped: `the reviewed change edits ${name}` };
  try {
    const found = statOrNone(path);
    if (git("cat-file", "-e", `${sha}:${name}`).status !== 0) return found ? edited : "absent";
    const changed = git("diff", "--name-only", sha, "--", file);
    if (changed.status !== 0) return { skipped: `whether the change edits ${name} could not be read` };
    if (changed.stdout.trim()) return edited;
    if (!found?.isFile()) return "same";
    const text = (bytes) => bytes.toString("latin1").replaceAll("\r\n", "\n");
    const held = git.with({ encoding: "buffer" }, "cat-file", "blob", `${sha}:${name}`);
    if (held.status === 0 && text(held.stdout) === text(readFileSync(path))) return "same";
    return { skipped: `${name} is checked out with other content than at the review base` };
  } catch (error) {
    return { skipped: `${name} could not be read (${error.code ?? error.message})` };
  }
}

/** What `setup-apply.mjs --check` said, as {read(key)}, or {skipped} when it did not run. */
function readLayer(root, notes) {
  const check = spawnSync(process.execPath, [APPLY, "--check", "--root", root], { encoding: "utf8", timeout: 60000 });
  const said = (check.stderr ?? "").trim();
  if (check.status !== 0 && check.status !== 1) return { skipped: said || "the reader did not run" };
  for (const line of check.stdout.split("\n")) if (line.startsWith("WARN ")) notes.push(line);
  if (/^INFO \S+: absent;/m.test(check.stdout)) return { read: () => ({}) };
  if (!/^PASS /m.test(check.stdout)) {
    for (const line of said.split("\n").filter(Boolean)) notes.push(`WARN ${line.replace(/^setup-apply: (WARN )?/, "")}`);
    return { read: () => ({ dropped: true }) };
  }
  return {
    read(key) {
      const passed = new RegExp(`^PASS ${key}: (.*)$`, "m").exec(check.stdout);
      if (passed) return passed[1] === "(unset)" ? {} : { value: passed[1] };
      const bad = new RegExp(`^WARN \\S+: ${key}=(.*) is not `, "m").exec(check.stdout);
      return { invalid: bad ? bad[1] : "(unreadable)" };
    },
  };
}

/** git in `root`; `with` takes spawn options first. */
function gitIn(root) {
  const run = (options, ...args) => spawnSync("git", ["-C", root, ...args], { encoding: "utf8", timeout: 60000, ...options });
  return Object.assign((...args) => run({}, ...args), { root, with: run });
}

/** The repository layer: {name, read(key)} or {skipped}. Notes collect what the reader said. */
function repositoryLayer(opts, notes) {
  const given = opts.root ?? process.env.CLAUDE_PROJECT_DIR;
  const start = resolve(given ?? process.cwd());
  const top = gitIn(start)("rev-parse", "--show-toplevel");
  if (top.status !== 0) return { skipped: "the root is not in a git working tree" };
  const root = realOr(given ? start : top.stdout.trim());
  if (contains(root, realOr(homedir()))) return { skipped: "the root is the home directory or holds it" };
  const git = gitIn(root);
  const base = git("rev-parse", "--verify", "--quiet", "--end-of-options", `${opts.base}^{commit}`);
  if (base.status !== 0) return { skipped: `the review base ${JSON.stringify(opts.base)} is not a commit here` };
  const sha = base.stdout.trim();
  const { home } = resolveHome(["--root", root]);
  const file = `${home ?? DEFAULT_HOME}/review.yaml`;
  const prefix = git("rev-parse", "--show-prefix");
  if (prefix.status !== 0) return { skipped: "the root's place in the git working tree could not be read" };
  const under = prefix.stdout.replace(/\r?\n$/, "");
  const name = under + file;
  const state = sinceBase(git, { sha, home, baseHome: homeAtBase(git, sha, under).home, file, name });
  if (state.skipped) return state;
  return { name, ...(state === "absent" ? { read: () => ({}) } : readLayer(root, notes)) };
}

function main(argv) {
  if (argv.includes("--help") || argv.includes("-h")) return void process.stdout.write(USAGE);
  const opts = parseArgs(argv);
  const notes = [];
  const repository = repositoryLayer(opts, notes);
  if (repository.skipped) notes.push(`INFO repository layer skipped: ${repository.skipped}`);
  for (const [key, raw] of opts.options) {
    const { initial, valid } = KEYS[key];
    const layers = [];
    if (raw !== "" && !raw.startsWith("${user_config.") && raw !== initial) {
      if (valid(raw)) layers.push({ name: "userConfig", value: raw });
      else {
        layers.push({ name: "userConfig", invalid: raw });
        notes.push(`WARN userConfig: ${key}=${JSON.stringify(raw)} is not valid; that layer is dropped`);
      }
    }
    if (!repository.skipped) layers.push({ name: repository.name, ...repository.read(key) });
    const { value, from, note } = resolveKey(key, layers);
    process.stdout.write(note ? `${key}: ${value} is not a tier (${from}); ${note}\n` : `${key}: ${value} (${from})\n`);
  }
  for (const line of notes) process.stdout.write(`${line}\n`);
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) main(process.argv.slice(2));
