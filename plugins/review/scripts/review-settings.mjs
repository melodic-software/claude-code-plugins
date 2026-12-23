#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { homedir } from "node:os";
import { dirname, join, relative, resolve, sep, isAbsolute } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const PLUGIN = join(dirname(fileURLToPath(import.meta.url)), "..");
const APPLY = join(PLUGIN, "skills", "setup", "scripts", "setup-apply.mjs");
const RESOLVER = join(PLUGIN, "lib", "resolve-convention-home.sh");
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
  --base    the review diff base; the repository file is skipped when the change since it edits that file
            or moves the convention home that holds it
Exit: 0 resolved, invalid and skipped layers named; 2 usage.
`;

/** One key over its layers: {value, from, note}. Each layer is {name, value} or {name, invalid}. */
function resolveKey(key, layers) {
  const { initial, everyRowOnInvalid } = KEYS[key];
  const set = layers.filter((layer) => layer.value !== undefined || layer.invalid !== undefined);
  const last = set.at(-1);
  if (last?.value !== undefined) return { value: last.value, from: last.name };
  if (last && everyRowOnInvalid) return { value: last.invalid, from: last.name, note: "every row attempted" };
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

/** The convention home the reader uses for this root, in the working tree or at a commit: {home} or {error}. */
function conventionHome(root, ref) {
  const out = spawnSync("bash", [RESOLVER, "--root", root, ...(ref ? ["--ref", ref] : [])], { encoding: "utf8", timeout: 60000 });
  if (out.status === 0) return { home: out.stdout.trim() };
  if ([1, 4, 5].includes(out.status)) return { home: DEFAULT_HOME };
  const lines = (out.stderr ?? "").split("\n").filter((line) => line && !line.startsWith("duplicate:"));
  return { error: lines[0] ?? "the convention-home resolver did not run" };
}

/** The repository layer: {name, read(key)} or {skipped}. Notes collect what the reader said. */
function repositoryLayer(opts, notes) {
  const cwd = resolve(opts.root ?? process.env.CLAUDE_PROJECT_DIR ?? process.cwd());
  const git = (...args) => spawnSync("git", ["-C", cwd, ...args], { encoding: "utf8", timeout: 60000 });
  const top = git("rev-parse", "--show-toplevel");
  if (top.status !== 0) return { skipped: "the root is not in a git working tree" };
  const root = opts.root ?? process.env.CLAUDE_PROJECT_DIR ? cwd : top.stdout.trim();
  if (contains(root, homedir())) return { skipped: "the root is the home directory or holds it" };
  const base = git("rev-parse", "--verify", "--quiet", "--end-of-options", `${opts.base}^{commit}`);
  if (base.status !== 0) return { skipped: `the review base ${JSON.stringify(opts.base)} is not a commit here` };
  const now = conventionHome(root);
  const before = conventionHome(root, base.stdout.trim());
  if (now.home !== before.home) return { skipped: "the convention home differs from the one at the review base" };
  if (now.error) return { skipped: now.error };
  const inRoot = (...args) => spawnSync("git", ["-C", root, ...args], { encoding: "utf8", timeout: 60000 });
  const prefix = inRoot("rev-parse", "--show-prefix");
  if (prefix.status !== 0) return { skipped: "the root's place in the git working tree could not be read" };
  const path = `${now.home}/review.yaml`;
  const name = prefix.stdout.replace(/\r?\n$/, "") + path;
  const changed = inRoot("diff", "--name-only", base.stdout.trim(), "--", path);
  const untracked = inRoot("ls-files", "--others", "--exclude-standard", "--", path);
  if (changed.status !== 0 || untracked.status !== 0) return { skipped: `whether the change edits ${name} could not be read` };
  if (changed.stdout.trim() || untracked.stdout.trim()) return { skipped: `the reviewed change edits ${name}` };
  const check = spawnSync(process.execPath, [APPLY, "--check", "--root", root], { encoding: "utf8", timeout: 60000 });
  if (check.status !== 0 && check.status !== 1) return { skipped: (check.stderr ?? "").trim() || "the reader did not run" };
  for (const line of check.stdout.split("\n")) if (line.startsWith("WARN ")) notes.push(line);
  if (/^INFO \S+: absent;/m.test(check.stdout)) return { name, read: () => ({}) };
  return {
    name,
    read(key) {
      const passed = new RegExp(`^PASS ${key}: (.*)$`, "m").exec(check.stdout);
      if (passed) return passed[1] === "(unset)" ? {} : { value: passed[1] };
      const bad = new RegExp(`^WARN \\S+: ${key}=(.*) is not `, "m").exec(check.stdout);
      return { invalid: bad ? bad[1] : "(unreadable)" };
    },
  };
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
