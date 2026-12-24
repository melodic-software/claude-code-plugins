// GENERATED from lib/setup-apply.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { spawnSync } from "node:child_process";
import { readFileSync, realpathSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import {
  gitIn,
  isPlainFile,
  lstatOrNull,
  printable,
  Refusal,
  readFileAtRef,
  readRepoFile,
  real,
  refuse,
  resolveGitRef,
  why,
  writeRepoFile,
} from "./setup-apply-repo.mjs";
import {
  AGAINST,
  allowedText,
  allows,
  contentLine,
  defaultText,
  flatten,
  indentOf,
  isCollection,
  META_KEYS,
  PROVENANCE,
  parseSource,
  sourceText,
  topLevelLines,
  trimWs,
  validate,
  written,
} from "./setup-apply-schema.mjs";

export { checksData, flatten, topLevelLines, validateData } from "./setup-apply-schema.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const DEFAULT_HOME = "docs/conventions";
const REGION_BEGIN = "<!-- BEGIN GENERATED: convention-home -->";
const REGION_END = "<!-- END GENERATED: convention-home -->";
const INDEX_NAME = "conventions-index.md";
const INSTRUCTION_FILES = ["AGENTS.md", "CLAUDE.md"];

function consumeValueFlag(argv, i, flag, msg) {
  if (i + 1 >= argv.length) refuse(`${flag} needs ${msg}`, 2);
  return argv[i + 1];
}

const BOOL_FLAGS = { "--decline": "decline", "--yes": "yes", "--check": "check", "--state": "state" };

function parseValueFlag(opts, argv, i, { withRef, withDefault }) {
  const a = argv[i];
  if (a === "--root") { opts.root = consumeValueFlag(argv, i, "--root", "a directory"); return true; }
  if (withDefault && a === "--default") { opts.defaults.push(consumeValueFlag(argv, i, "--default", "a key")); return true; }
  if (a === "--home") { opts.home = consumeValueFlag(argv, i, "--home", "a repo-relative directory"); return true; }
  if (withRef && a === "--ref") { opts.ref = consumeValueFlag(argv, i, "--ref", "a commit id or origin/<name>"); return true; }
  return false;
}

function parseArgLoop(argv, withRef, withDefault, usage) {
  const opts = { root: "", yes: false, check: false, state: false, ref: null, home: null, decline: false, pairs: [], defaults: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (parseValueFlag(opts, argv, i, { withRef, withDefault })) { i++; continue; }
    if (Object.hasOwn(BOOL_FLAGS, a)) { opts[BOOL_FLAGS[a]] = true; continue; }
    if (/^[^=-][^=]*=/.test(a)) { opts.pairs.push(a); continue; }
    refuse(`unexpected argument: ${a}; ${usage}`, 2);
  }
  return opts;
}

const isValidRefArg = (r) =>
  /^[0-9a-f]{40}$/.test(r) || (/^origin\/[A-Za-z0-9._/-]+$/.test(r) && !r.includes("..") && !r.startsWith("origin/-"));

const hasDeclineConflict = (opts) => Boolean(opts.check || opts.pairs.length || opts.defaults.length || opts.home !== null);
const hasStateConflict = (opts) => Boolean(opts.yes || opts.check || opts.decline || opts.ref !== null || opts.home !== null || opts.pairs.length || opts.defaults.length);

function validateParsedOpts(opts) {
  if (opts.check && opts.pairs.length) refuse("--check takes no <key>=<value> arguments", 2);
  if (opts.check && opts.defaults.length) refuse("--check takes no --default arguments", 2);
  if (opts.decline && hasDeclineConflict(opts)) {
    refuse("--decline takes no <key>=<value> arguments, --default, --home or --check", 2);
  }
  if (opts.home !== null && opts.check) refuse("--home is a write option; --check reads the bound home", 2);
  if (opts.ref !== null && !opts.check) refuse("--ref is a --check option; a write always targets the working tree", 2);
  if (opts.ref !== null && !isValidRefArg(opts.ref)) {
    refuse(`invalid --ref ${JSON.stringify(opts.ref)}; expected a 40-hex commit id or origin/<name>`, 2);
  }
  if (opts.state && hasStateConflict(opts)) {
    refuse("--state takes only --root; it writes nothing", 2);
  }
}

function parseArgs(argv, withRef, withDefault) {
  const usage = `usage: setup-apply.mjs [--root <dir>] [--yes] [--home <dir>]${withDefault ? " [--default <key>] ..." : ""} <key>=<value> ... | --decline | --state | --check${withRef ? " [--ref <ref>]" : ""}`;
  const opts = parseArgLoop(argv, withRef, withDefault, usage);
  validateParsedOpts(opts);
  return opts;
}

function retirementRecords(text) {
  const records = [];
  let current = null;
  for (const l of text.split("\n")) {
    const line = l.replace(/\r$/, "");
    if (line === "---") {
      current = Object.create(null);
      records.push(current);
      continue;
    }
    const m = current === null ? null : /^([a-z_]+):[ \t]*(.*)$/.exec(line);
    if (m) current[m[1]] = trimWs(m[2]).replace(/^(["'])(.*)\1$/, "$2");
  }
  return records;
}
const safeRecordPath = (p) =>
  typeof p === "string" && p !== "" && !/^[/~]|[\\\x00-\x1f\x7f]/.test(p) && p.split("/").every((s) => s !== "" && s !== "." && s !== "..");

const topScalars = (text) => new Map((flatten(text).records ?? []).filter((r) => !r.nested).map((r) => [r.top, r.value]));

const warnLines = (rel, problems) => process.stdout.write(printable(problems.map((p) => `WARN ${rel}: ${p.msg}\n`).join("")));
const passLine = (k, value) => process.stdout.write(printable(`PASS ${k}: ${value(k) ?? "(unset)"}\n`));
export function perKeyReport({ rel, keys, problems, value }) {
  warnLines(rel, problems);
  if (problems.some((p) => p.kind === "parse" || p.kind === "file")) return 1;
  for (const k of Object.keys(keys)) {
    if (!problems.some((p) => p.key === k)) passLine(k, value);
  }
  return problems.length ? 1 : 0;
}
export function wholeFileReport({ rel, keys, problems, value }) {
  warnLines(rel, problems);
  if (problems.some((p) => p.kind !== "unknown")) return 1;
  for (const k of Object.keys(keys)) passLine(k, value);
  return problems.length ? 1 : 0;
}

export function run(config) {
  try {
    process.exitCode = main(config, process.argv.slice(2));
  } catch (e) {
    const message = e instanceof Refusal ? e.message : `${why(e)}; nothing written`;
    process.stderr.write(`setup-apply: ${printable(String(message).replace(/[\r\n]+/g, " "))}\n`);
    process.exitCode = e instanceof Refusal ? e.code : 1;
  }
}

function resolveRepoRoot(rawRoot) {
  let root = rawRoot;
  if (!root) {
    const git = gitIn(process.cwd(), "rev-parse", "--show-toplevel");
    if (git.status !== 0) refuse("not inside a git working tree; pass --root <dir>", 2);
    root = git.stdout.trim();
  }
  try {
    root = realpathSync(root);
  } catch (e) {
    if (e.code === "ENOENT" || e.code === "ENOTDIR") refuse(`root is not a directory: ${root}`, 2);
    refuse(`root ${root}: could not resolve it (${why(e)}); nothing written`);
  }
  if (!lstatOrNull(root, "root")?.isDirectory()) refuse(`root is not a directory: ${root}`, 2);
  return root;
}

function loadSchemaAndAgainst(config) {
  let schema;
  try {
    schema = JSON.parse(readFileSync(config.schema, "utf8"));
  } catch (e) {
    refuse(`could not read the schema ${config.schema} (${why(e)})`, 2);
  }
  const keys = Object.fromEntries(Object.entries(schema.properties).filter(([k]) => !META_KEYS.has(k)));
  let against = null;
  if (config.provenance) {
    const manifest = config.manifest ?? join(dirname(dirname(config.schema)), ".claude-plugin", "plugin.json");
    let version;
    try { ({ version } = JSON.parse(readFileSync(manifest, "utf8"))); }
    catch (e) { refuse(`could not read the plugin manifest ${manifest} (${why(e)})`, 2); }
    if (typeof version !== "string" || !/^[0-9A-Za-z.+-]+$/.test(version)) refuse(`the plugin manifest ${manifest} names no version`, 2);
    if (!Object.hasOwn(schema.properties, AGAINST) || !Object.hasOwn(schema.properties, PROVENANCE)) {
      refuse(`the schema does not declare ${AGAINST} and ${PROVENANCE}, which provenance writes`, 2);
    }
    against = `${config.plugin}@${version}`;
  }
  return { schema, keys, against };
}

function recordedIn(text) {
  const records = flatten(text).records ?? [];
  const entries = new Map();
  for (const r of records.filter((r) => r.top === PROVENANCE && r.nested)) {
    const source = parseSource(r.value);
    if (source) entries.set(trimWs(r.path.slice(r.path.indexOf(".") + 1)), source);
  }
  return {
    against: records.find((r) => r.top === AGAINST && !r.nested)?.value ?? null,
    entries,
    present: topLevelLines(text).some((t) => t.key === PROVENANCE),
  };
}

function computeDrift(text, rec, keys, against) {
  const out = { stale: [], moved: [] };
  if (rec.against === against) return out;
  const scalars = topScalars(text);
  for (const [k, spec] of Object.entries(keys)) {
    const now = defaultText(spec);
    if (now === null || isCollection(spec) || !scalars.has(k)) continue;
    const { source, seen } = rec.entries.get(k) ?? { source: "chosen", seen: null };
    const value = scalars.get(k);
    if (source === "default" && value !== now) out.stale.push({ k, from: value, to: now });
    if (source === "chosen" && seen !== null && seen !== now) out.moved.push({ k, value, from: seen, to: now });
  }
  return out;
}

function loadRetiredRecord(config, rel) {
  const manifest = config.retirements ?? join(dirname(dirname(config.schema)), "retirements.yaml");
  let manifestText;
  try { manifestText = readFileSync(manifest, "utf8"); }
  catch (e) { refuse(`could not read the retirements manifest ${manifest} (${why(e)})`, 2); }
  const record = retirementRecords(manifestText).find((r) => r.id === config.retired);
  if (!record) refuse(`the retirements manifest ${manifest} has no record ${config.retired}`, 2);
  if (record.kind !== "file" || record.action !== "migrate") refuse(`record ${config.retired} is not a migrate record of kind file`, 2);
  if (!safeRecordPath(record.path) || record.path === rel) refuse(`record ${config.retired} names an invalid path ${JSON.stringify(record.path)}`, 2);
  return record;
}

function readRetiredFile(config, root, rel) {
  if (!config.retired) return null;
  const record = loadRetiredRecord(config, rel);
  if ((record.status ?? "active") !== "active" || !isPlainFile(root, record.path)) return null;
  const text = readRepoFile(root, record.path);
  if (text === null) return null;
  if (record.content_match !== undefined) {
    const grep = spawnSync("grep", ["-Eq", "-e", record.content_match], { cwd: HERE, input: text.replace(/\r$/gm, ""), encoding: "utf8" });
    if (grep.error || grep.status > 1) refuse(`record ${config.retired}: grep could not apply its content_match`, 2);
    if (grep.status !== 0) return null;
  }
  return { path: record.path, text };
}

function readOldJson(old, values, bad) {
  let doc;
  try { doc = JSON.parse(old.text); }
  catch (e) { refuse(`${old.path}: ${why(e)}; carry its values by hand; nothing written`); }
  if (doc === null || typeof doc !== "object" || Array.isArray(doc)) refuse(`${old.path} is not a JSON object; carry its values by hand; nothing written`);
  for (const [k, v] of Object.entries(doc)) {
    if (META_KEYS.has(k)) continue;
    if (["string", "number", "boolean"].includes(typeof v)) values.set(k, String(v));
    else bad.add(`${k} holds ${v === null ? "null" : "a map or a list"}`);
  }
}

function readOldYaml(old, values, bad) {
  const parsed = flatten(old.text);
  if (parsed.error) refuse(`${old.path}: ${parsed.error}; carry its values by hand; nothing written`);
  for (const r of parsed.records) {
    if (META_KEYS.has(r.top)) continue;
    if (r.nested) bad.add(`${r.top} holds a map or a list`);
    else values.set(r.top, r.value);
  }
  for (const { key } of topLevelLines(old.text)) {
    if (!META_KEYS.has(key) && !parsed.records.some((r) => r.top === key)) bad.add(`${key} is empty`);
  }
  return recordedIn(old.text);
}

function readOldConfig(old) {
  const values = new Map();
  const bad = new Set();
  const rec = old.path.endsWith(".json") ? (readOldJson(old, values, bad), null) : readOldYaml(old, values, bad);
  return { values, rec, bad: [...bad] };
}

function runConventionResolver(config, args, input) {
  const resolver = config.resolver ?? join(HERE, "resolve-convention-home.sh");
  if (!lstatOrNull(resolver, "the convention-home resolver")) {
    refuse(`the convention-home resolver ${resolver} is missing; nothing written`, 2);
  }
  const r = spawnSync("bash", [resolver, ...args], { cwd: HERE, input, encoding: "utf8" });
  if (r.error) refuse(`cannot run bash: ${why(r.error)}`, 2);
  const lines = (r.stderr ?? "").split("\n").filter(Boolean);
  for (const l of lines.filter((l) => l.startsWith("duplicate:"))) process.stderr.write(printable(`setup-apply: WARN ${l}\n`));
  return { status: r.status, out: (r.stdout ?? "").trim(), message: lines.find((l) => !l.startsWith("duplicate:")) ?? "" };
}

function applyRequestedHome(config, rawHome, home, state) {
  const asked = /[`\r\n]/.test(rawHome)
    ? { status: 1, out: "" }
    : runConventionResolver(config, ["-"], `${REGION_BEGIN}\n\`${rawHome}\`\n${REGION_END}\n`);
  if (asked.status !== 0) refuse(`--home ${JSON.stringify(rawHome)} is not a repo-relative directory of [A-Za-z0-9._-] segments`, 2);
  if (state === "unbound") return asked.out;
  if (asked.out !== home) refuse(`--home ${asked.out} differs from the ${state === "bound" ? "bound" : "default"} home ${home}; nothing written`, 2);
  return home;
}

function resolveConventionHomeState(config, root, opts, sha) {
  const bound = runConventionResolver(config, ["--root", root, ...(sha ? ["--ref", sha] : [])]);
  const state = { 0: "bound", 1: "unbound", 4: "declined", 5: "inapplicable" }[bound.status];
  if (state === undefined) {
    refuse(`${bound.message || `the convention-home resolver exited ${bound.status}`}; nothing written`, bound.status === 3 ? 1 : 2);
  }
  let home = state === "bound" ? bound.out : DEFAULT_HOME;
  if (opts.home !== null) home = applyRequestedHome(config, opts.home, home, state);
  return { home, state };
}

const eolOf = (text) => {
  const crlf = (text.match(/\r\n/g) ?? []).length;
  return crlf && crlf === (text.match(/\n/g) ?? []).length ? "\r\n" : "\n";
};
const appendLines = (text, lines) => {
  const eol = eolOf(text);
  const tail = text === "" || text.endsWith("\n") ? "" : eol;
  return `${text}${tail}${lines.join(eol)}${eol}`;
};
const isShim = (text) => {
  const lines = text.replace(/^\ufeff/, "").split("\n").map((l) => l.trim()).filter(Boolean);
  return lines.length > 0 && lines.every((l) => l === "@AGENTS.md");
};
const makeRegionLines = (home, pointer) => [
  REGION_BEGIN,
  ...(pointer
    ? [`Team conventions live in \`${home}\` — read the topic doc there`, "before changing a governed surface."]
    : ["This repository declined a convention home; plugins use their bundled defaults.", "declined"]),
  REGION_END,
];

function peekInstructionFile(root, file) {
  const st = lstatOrNull(join(root, file), file);
  if (!st) return null;
  if (!st.isSymbolicLink()) return { file, text: readRepoFile(root, file), link: false, real: real(join(root, file), file) };
  try {
    return { file, text: readFileSync(join(root, file), "utf8"), link: true, real: realpathSync(join(root, file)) };
  } catch {
    return { file, text: "", link: true, real: null };
  }
}

function planConventionRegion(root, lines) {
  const present = INSTRUCTION_FILES.map((f) => peekInstructionFile(root, f)).filter(Boolean);
  for (const f of present) {
    if (f.text.split("\n").some((l) => l.trim() === REGION_BEGIN)) {
      refuse(`${f.file} has a convention-home region with no pointer line; name the home inside it by hand; nothing written`);
    }
  }
  let chosen = present.find((f) => f.file === "AGENTS.md") ?? present.find((f) => !isShim(f.text)) ?? { file: "AGENTS.md", text: null };
  if (chosen.link) chosen = present.find((f) => !f.link && f.real === chosen.real) ?? chosen;
  if (chosen.link) refuse(`${chosen.file} is a symlink; refusing to write through it; nothing written`);
  const text = chosen.text ?? "";
  return { file: chosen.file, existing: chosen.text, proposed: appendLines(text, text === "" ? lines : ["", ...lines]) };
}

function planGitignore(root, home) {
  const line = `${home}/**/*.local.*`;
  const existing = readRepoFile(root, ".gitignore");
  if (existing !== null && existing.split("\n").some((l) => l.replace(/\r$/, "").trim() === line)) return { line, existing, proposed: null };
  return { line, existing, proposed: appendLines(existing ?? "", [line]) };
}

function handleDeclineMode(config, root, home, state) {
  if (state === "declined") {
    process.stdout.write("this repository already declined a convention home; nothing written\n");
    return 0;
  }
  if (state === "bound") refuse(`this repository binds ${home}; there is no offer to decline; nothing written`);
  if (state === "inapplicable") refuse("no convention home applies to this root; there is no offer to decline; nothing written");
  const plan = planConventionRegion(root, makeRegionLines(home, false));
  writeRepoFile(config, root, plan.file, plan.proposed, plan.existing);
  process.stdout.write(`wrote ${plan.file}: a convention-home region recording that this repository declined a home\n`);
  return 0;
}

function vetSetting(keys, rel, k, v) {
  if (!Object.hasOwn(keys, k)) return { error: `${k} is not a key of ${rel} (keys: ${Object.keys(keys).join(", ")})` };
  const spec = keys[k];
  const values = allowedText(spec);
  if (values === null || isCollection(spec)) {
    return { error: `${k} takes ${values ?? "a value setup-apply does not check"} and is not set from the command line; edit ${rel} by hand` };
  }
  const control = [...v].some((c) => {
    const n = c.codePointAt(0);
    return n < 0x20 || (n >= 0x7f && n <= 0x9f) || n === 0x2028 || n === 0x2029;
  });
  if (control) return { error: `${k}: the value holds a control character or a line or paragraph separator` };
  const w = written(spec, v);
  if (/^["']/.test(v) || !allows(spec, w, v)) return { error: `${k}=${v} is not ${values}` };
  return { written: w, value: v };
}

function parseCliPairs(pairs, keys, rel) {
  const wanted = new Map();
  for (const pair of pairs) {
    const eq = pair.indexOf("=");
    const k = pair.slice(0, eq).trim();
    if (wanted.has(k)) refuse(`${k} is given more than once; pass each key once; nothing written`);
    const vetted = vetSetting(keys, rel, k, pair.slice(eq + 1));
    if (vetted.error) refuse(`${vetted.error}; nothing written`);
    wanted.set(k, vetted);
  }
  return wanted;
}

function parseCliDefaults(defaults, wanted, keys, rel) {
  const defaulted = new Map();
  for (const k of defaults) {
    if (wanted.has(k) || defaulted.has(k)) refuse(`${k} is given more than once; pass each key once; nothing written`);
    if (!Object.hasOwn(keys, k)) refuse(`${k} is not a key of ${rel} (keys: ${Object.keys(keys).join(", ")}); nothing written`);
    const spec = keys[k];
    const value = defaultText(spec);
    const w = value === null ? "" : written(spec, value);
    if (value === null || allowedText(spec) === null || isCollection(spec) || !allows(spec, w, value)) {
      refuse(`${k} has no plugin default --default can write; nothing written`);
    }
    defaulted.set(k, { written: w, value });
  }
  return defaulted;
}

function parseCliSettings(opts, keys, rel) {
  const wanted = parseCliPairs(opts.pairs, keys, rel);
  const defaulted = parseCliDefaults(opts.defaults, wanted, keys, rel);
  return { wanted, defaulted, settings: [...wanted, ...defaulted] };
}

const formatNoRecord = (rel, rec) => (rec.present ? "" : `INFO ${rel}: no provenance recorded; each value is read as chosen\n`);
const formatMovedLines = (rel, moved) =>
  moved.map(({ k, value, from, to }) => `WARN ${rel}: ${k}=${value} was chosen by the team; its plugin default changed from ${from} to ${to}; the value is kept\n`).join("");

function runCheckMode({ config, existing, rel, keys, against, check }) {
  if (existing === null) {
    process.stdout.write(`INFO ${rel}: absent; every key resolves from userConfig or its default\n`);
    return 0;
  }
  const records = flatten(existing).records ?? [];
  const leaves = (k) => records.filter((r) => r.top === k && r.nested).map((r) => `${r.path.slice(r.path.indexOf(".") + 1)}=${r.value}`).join(", ");
  const present = new Set(topLevelLines(existing).map((t) => t.key));
  const scalars = new Map(records.filter((r) => !r.nested).map((r) => [r.top, r.value]));
  const value = (k) => {
    if (!present.has(k)) return null;
    if (isCollection(keys[k])) return leaves(k) || "[]";
    const parsed = scalars.get(k) ?? "";
    if (parsed === "" || parsed.trim() !== parsed) return JSON.stringify(parsed);
    return spawnSync("bash", [config.reader, "-", k], { cwd: HERE, input: existing, encoding: "utf8" }).stdout.trim();
  };
  const problems = check(existing);
  const code = (config.report ?? perKeyReport)({ rel, keys, problems, value });
  if (against === null || problems.some((p) => p.kind === "parse" || p.kind === "file")) return code;
  const rec = recordedIn(existing);
  const { stale, moved } = computeDrift(existing, rec, keys, against);
  const from = rec.against ?? "an unrecorded version";
  process.stdout.write(
    printable(
      formatNoRecord(rel, rec) +
        stale.map(({ k, from: oldVal, to }) => `INFO ${rel}: ${k}=${oldVal} is marked default, written against ${from}; the plugin default is now ${to}, and a write with --yes sets it\n`).join("") +
        formatMovedLines(rel, moved),
    ),
  );
  return moved.length ? 1 : code;
}

function resolveStaleCarryUpdate(k, v, oldDrift, keys, rel) {
  const stale = oldDrift.stale.find((s) => s.k === k);
  const update = stale ? vetSetting(keys, rel, k, stale.to) : null;
  const usable = Boolean(update && !update.error);
  return { stale, update: usable ? update : null, effective: usable ? stale.to : v };
}

function carryOldEntry({ k, v, old, oldRec, oldDrift, keys, rel, wanted, defaulted, setInNew, afterRun, carried, kept }) {
  const { stale, update, effective } = resolveStaleCarryUpdate(k, v, oldDrift, keys, rel);
  const cli = wanted.get(k) ?? defaulted.get(k);
  if (cli) {
    if (cli.value !== effective) kept.push(`${k}=${effective}: the command line sets ${k}=${cli.value}`);
    return "";
  }
  if (setInNew.has(k)) {
    if (afterRun(k) !== effective) kept.push(`${k}=${effective}: ${rel} sets ${k}=${afterRun(k) ?? ""}`);
    return "";
  }
  const vetted = update ?? vetSetting(keys, rel, k, v);
  if (vetted.error) { kept.push(vetted.error); return ""; }
  carried.set(k, { ...vetted, source: oldRec?.entries.get(k)?.source ?? "chosen" });
  return vetted === update
    ? `INFO ${old.path}: ${k}=${v} is marked default, written against ${oldRec.against ?? "an unrecorded version"}; it is carried at the plugin default now, ${stale.to}\n`
    : "";
}

function computeMigration({ old, existing, stale, against, keys, rel, wanted, defaulted, bothLine }) {
  const carried = new Map();
  const kept = [];
  if (old === null) return { carried, removeOld: false, migrateNotes: "" };
  const { values, rec: oldRec, bad } = readOldConfig(old);
  const oldDrift = against === null || oldRec === null ? { stale: [], moved: [] } : computeDrift(old.text, oldRec, keys, against);
  const inNew = existing === null ? new Map() : topScalars(existing);
  const setInNew = new Set(existing === null ? [] : topLevelLines(existing).map((t) => t.key));
  const afterRun = (k) => stale.find((s) => s.k === k)?.to ?? inNew.get(k);
  kept.push(...bad);
  let carriedNotes = "";
  for (const [k, v] of values) {
    carriedNotes += carryOldEntry({ k, v, old, oldRec, oldDrift, keys, rel, wanted, defaulted, setInNew, afterRun, carried, kept });
  }
  carriedNotes += formatMovedLines(rel, oldDrift.moved.filter(({ k }) => carried.has(k)));
  const migrateNotes = printable(
    bothLine + carriedNotes + kept.map((l) => `WARN ${old.path}: ${l}; not carried\n`).join("") +
      (kept.length ? `${old.path} is left in place: carry each value above by hand, then clean it\n` : ""),
  );
  return { carried, removeOld: kept.length === 0, migrateNotes };
}

function spliceProvenanceBlock(lines, tops, pad, block, appended) {
  const at = tops.find((t) => t.key === PROVENANCE)?.at;
  const [head, ...rest] = block;
  const body = rest.map((l) => pad + l);
  if (at === undefined) {
    appended.push(pad + head, ...body);
    return;
  }
  let end = at;
  for (let i = at + 1; i < lines.length && (!contentLine(lines[i]) || indentOf(lines[i]) > indentOf(lines[at])); i++) {
    if (contentLine(lines[i])) end = i;
  }
  lines.splice(at, end - at + 1, lines[at].match(/^\s*/)[0] + head, ...body);
}

function buildProposedYaml({ existing, writes, updates, against, keys, schema, rel, wanted, defaulted, carried, rec }) {
  const held = new Set([...(existing === null ? [] : topLevelLines(existing).map((t) => t.key)), ...writes.map(([k]) => k)]);
  const sourceOf = (k) =>
    defaulted.has(k) ? "default" : wanted.has(k) ? "chosen" : carried.has(k) ? carried.get(k).source : (rec.entries.get(k)?.source ?? "chosen");
  const entries = Object.keys(keys)
    .filter((k) => held.has(k) && !isCollection(keys[k]) && allowedText(keys[k]) !== null)
    .map((k) => `  ${k}: ${sourceText(sourceOf(k), defaultText(keys[k]))}`);
  const block = against === null ? [] : [`${PROVENANCE}:`, ...entries];
  if (existing === null) {
    const head = against === null ? [] : [`${AGAINST}: ${against}`];
    return [`# yaml-language-server: $schema=${schema.$id}`, ...head, ...writes.map(([k, { written: w }]) => `${k}: ${w}`), ...block, ""].join("\n");
  }
  const eol = eolOf(existing);
  if (eol === "\n" && existing.includes("\r\n")) refuse(`${rel} mixes CRLF and LF line endings; make them one kind first; nothing written`);
  const lines = existing.split(eol);
  if (lines.at(-1) === "") lines.pop();
  const tops = topLevelLines(existing);
  const pad = against === null || !tops.length ? "" : " ".repeat(indentOf(lines[tops[0].at].replace(/^\ufeff/, "")));
  const appended = [];
  const set = (k, w) => {
    const line = tops.find((t) => t.key === k);
    if (line) lines[line.at] = `${lines[line.at].match(/^\s*/)[0]}${k}: ${w}`;
    else appended.push(`${pad}${k}: ${w}`);
  };
  for (const [k, { written: w }] of writes) set(k, w);
  if (against !== null) {
    for (const { k, to } of updates) set(k, written(keys[k], to));
    set(AGAINST, against);
    spliceProvenanceBlock(lines, tops, pad, block, appended);
  }
  lines.push(...appended);
  return `${lines.join(eol)}${eol}`;
}

function planIndexUpdate(root, indexRel, name, plugin) {
  if (indexRel === null) return null;
  const indexExisting = readRepoFile(root, indexRel);
  if (indexExisting !== null && indexExisting.includes(`](${name})`)) return null;
  const entry = `- [${name}](${name}) — settings written by the ${plugin} plugin's setup`;
  return {
    existing: indexExisting,
    proposed: indexExisting === null
      ? `# Convention index\n\nFiles the Claude Code plugins wrote in this home. Their names stay lowercase-kebab so the repository can rename them and update the pointer later.\n\n${entry}\n`
      : appendLines(indexExisting, [entry]),
  };
}

function planUnboundOffer(state, root, home, yes) {
  if (state !== "unbound") return { offer: null, offerRefused: null };
  try {
    return { offer: { region: planConventionRegion(root, makeRegionLines(home, true)), ignore: planGitignore(root, home) }, offerRefused: null };
  } catch (e) {
    if (!(e instanceof Refusal) || yes) throw e;
    return { offer: null, offerRefused: e.message.replace(/;? ?nothing written$/, "") };
  }
}

function printUnboundOffer({ offer, offerRefused, rel, home, changes, pending }) {
  if (offer === null) {
    process.stdout.write(
      printable(`No convention home is bound in this repository, and setup cannot add the pointer region: ${offerRefused}. Add the region by hand, or re-run with --home <dir>.\n`),
    );
    return;
  }
  const { region, ignore } = offer;
  process.stdout.write(
    printable(
      [
        `No convention home is bound in this repository. With the operator's confirmation, setup will:`,
        ...(pending && changes ? [`  - write ${rel} (the home is created if missing)`] : []),
        `  - add a convention-home region naming \`${home}\` to ${region.file}${region.existing === null ? " (created: neither AGENTS.md nor CLAUDE.md exists)" : ""}`,
        ignore.proposed === null
          ? `  - leave .gitignore as it is (it already holds ${ignore.line})`
          : `  - add the personal override ignore line ${ignore.line} to .gitignore so personal <concern>.local.* files stay untracked`,
        `Nothing is always-loaded: the region is one pointer line. ${pending ? "Nothing was written" : "Neither was written"}. Re-run with --yes once the operator confirms,`,
        `with --home <dir> to name a different home, or with --decline to record that this repository declines a home.`,
        "",
      ].join("\n"),
    ),
  );
}

function printConfirmationPreview(ctx) {
  const { old, migrateNotes, carried, rel, removeOld, existing, changes, proposed, migrating, provenanceNotes, root, index, indexRel, name, unbound, offer, offerRefused, home } = ctx;
  if (old !== null) {
    process.stdout.write(migrateNotes);
    process.stdout.write(printable([...carried].map(([k, { value }]) => `would carry ${k}=${value} from ${old.path} into ${rel}\n`).join("")));
    if (removeOld) process.stdout.write(printable(`would remove ${old.path}: every value in it would be in ${rel}\n`));
    if (existing === null && changes) process.stdout.write(printable(`would create ${rel}:\n${proposed}`));
    if (migrating) process.stdout.write(printable(`${old.path} would be migrated into ${rel}; nothing written. Re-run with --yes once the operator confirms.\n`));
  }
  if (existing !== null && changes) {
    process.stdout.write(provenanceNotes);
    const diff = spawnSync("diff", ["-u", "--label", `a/${rel}`, "--label", `b/${rel}`, join(root, rel), "-"], { cwd: HERE, input: proposed, encoding: "utf8" });
    process.stdout.write(printable(diff.stdout));
    process.stdout.write(`${rel} exists and would change; nothing written. Show this diff, and re-run with --yes once the operator confirms.\n`);
  }
  if (index !== null && index.existing !== null) {
    process.stdout.write(`${indexRel} exists and would list ${name}; nothing written. Re-run with --yes once the operator confirms.\n`);
  }
  if (unbound) printUnboundOffer({ offer, offerRefused, rel, home, changes, pending: true });
  return 3;
}

function commitOldRemoval(root, old, rel) {
  if (readRepoFile(root, old.path) !== old.text) refuse(`${old.path} changed while this ran; ${rel} is written and ${old.path} is left in place; run again`);
  try { rmSync(join(root, old.path)); }
  catch (e) { refuse(`${old.path}: could not remove it (${why(e)}); ${rel} is written`); }
  process.stdout.write(printable(`removed ${old.path}: every value in it is in ${rel}\n`));
}

function commitUnboundOffer(config, root, offer, home) {
  if (offer.ignore.proposed !== null) {
    writeRepoFile(config, root, ".gitignore", offer.ignore.proposed, offer.ignore.existing);
    process.stdout.write(printable(`wrote .gitignore: added ${offer.ignore.line} (personal override files stay untracked)\n`));
  }
  writeRepoFile(config, root, offer.region.file, offer.region.proposed, offer.region.existing);
  process.stdout.write(printable(`wrote ${offer.region.file}: added a convention-home region naming \`${home}\`\n`));
}

function commitWrites(ctx) {
  const { config, root, rel, proposed, existing, changes, provenanceNotes, updates, rec, unchanged, old, migrateNotes, carried, removeOld, index, indexRel, name, unbound, opts, offer, offerRefused, home } = ctx;
  if (changes) {
    writeRepoFile(config, root, rel, proposed, existing);
    process.stdout.write(provenanceNotes);
    process.stdout.write(printable(`wrote ${rel}\n${proposed}`));
    for (const { k, from, to } of updates) {
      process.stdout.write(printable(`updated ${k}: ${from} -> ${to}, its plugin default (it was marked default, written against ${rec.against ?? "an unrecorded version"})\n`));
    }
  } else {
    process.stdout.write(unchanged.replace(/; nothing written\n$/, "\n"));
  }
  if (old !== null) {
    process.stdout.write(migrateNotes);
    process.stdout.write(printable([...carried].map(([k, { value }]) => `carried ${k}=${value} from ${old.path}\n`).join("")));
  }
  if (removeOld) commitOldRemoval(root, old, rel);
  if (index !== null) {
    writeRepoFile(config, root, indexRel, index.proposed, index.existing);
    process.stdout.write(`wrote ${indexRel}: listed ${name}\n`);
  }
  if (unbound && !opts.yes) {
    printUnboundOffer({ offer, offerRefused, rel, home, changes, pending: false });
    return 0;
  }
  if (offer !== null) commitUnboundOffer(config, root, offer, home);
  return 0;
}

function checkExistingForWrite(existing, check, rewritten, rel, against) {
  if (existing === null) return;
  const found = check(existing);
  const blocking = found.filter((p) => p.kind !== "unknown" && !(p.fixable && rewritten(p.key)));
  if (blocking.length) refuse(`${rel}: ${blocking.map((p) => p.msg).join("; ")}; fix the file by hand, nothing written`);
  for (const p of found.filter((p) => p.kind === "unknown")) {
    const fate = p.entry && against !== null ? "the entry is dropped" : "it is ignored and its line is kept as written";
    process.stderr.write(printable(`setup-apply: WARN ${rel}: ${p.msg}; ${fate}\n`));
  }
}

function readExistingTarget(root, rel, opts, sha) {
  if (opts.ref === null) return { existing: readRepoFile(root, rel), exitCode: null };
  const at = readFileAtRef(root, rel, opts.ref, sha);
  if (at.mode) {
    process.stdout.write(`WARN ${rel} at ${opts.ref} (${sha}): not a regular file (mode ${at.mode})\n`);
    return { existing: null, exitCode: 1 };
  }
  process.stdout.write(`INFO read ${rel} at ${opts.ref}, commit ${sha}\n`);
  return { existing: at.text, exitCode: null };
}

function verifyProposedYaml(proposed, check, writes) {
  const problems = check(proposed).filter((p) => p.kind !== "unknown");
  if (problems.length) refuse(`the result would not validate: ${problems.map((p) => p.msg).join("; ")}; nothing written`);
  const readBack = topScalars(proposed);
  for (const [k, { value }] of writes) {
    if ((readBack.get(k) ?? "") !== value) refuse(`${k}=${value} would not read back as given; nothing written`);
  }
}

function computeWriteConfirmation(opts, { existing, changes, migrating, index, unbound, home }) {
  if (opts.yes) return false;
  return Boolean(
    (existing !== null && changes) ||
      migrating ||
      (index !== null && index.existing !== null) ||
      (unbound && home !== DEFAULT_HOME),
  );
}

function executeWriteFlow({ config, opts, root, home, state, rel, indexRel, name, schema, keys, against, check, wanted, defaulted, settings, existing, old, bothLine }) {
  const rec = existing === null ? { against: null, entries: new Map(), present: true } : recordedIn(existing);
  const { stale, moved } = against === null || existing === null ? { stale: [], moved: [] } : computeDrift(existing, rec, keys, against);
  const { carried, removeOld, migrateNotes } = computeMigration({ old, existing, stale, against, keys, rel, wanted, defaulted, bothLine });
  const writes = [...settings, ...carried];
  const given = (k) => wanted.has(k) || defaulted.has(k) || carried.has(k);
  const updates = stale.filter(({ k }) => !given(k));
  checkExistingForWrite(existing, check, (k) => given(k) || updates.some((u) => u.k === k), rel, against);

  const proposed = buildProposedYaml({ existing, writes, updates, against, keys, schema, rel, wanted, defaulted, carried, rec });
  verifyProposedYaml(proposed, check, writes);

  const changes = existing === null ? writes.length > 0 : proposed !== existing;
  const unchanged = existing === null ? `nothing in ${old?.path} can be carried into ${rel}; nothing written\n` : `${rel}: already configured; nothing written\n`;
  const index = planIndexUpdate(root, indexRel, name, config.plugin);
  const { offer, offerRefused } = planUnboundOffer(state, root, home, opts.yes);
  const provenanceNotes = against !== null && existing !== null ? printable(formatNoRecord(rel, rec) + formatMovedLines(rel, moved.filter(({ k }) => !given(k)))) : "";
  const unbound = state === "unbound";
  if (!changes && index === null && !unbound && !removeOld) {
    process.stdout.write(migrateNotes + unchanged);
    return 0;
  }
  const migrating = old !== null && (changes || removeOld);
  const needsConfirm = computeWriteConfirmation(opts, { existing, changes, migrating, index, unbound, home });
  const ctx = { config, root, rel, proposed, existing, changes, provenanceNotes, updates, rec, unchanged, old, migrateNotes, carried, removeOld, migrating, index, indexRel, name, unbound, opts, offer, offerRefused, home };
  return needsConfirm ? printConfirmationPreview(ctx) : commitWrites(ctx);
}

function resolveSetupState(config, opts, root, rel, existing) {
  const old = opts.check ? null : readRetiredFile(config, root, rel);
  const setupState = old === null ? (existing === null ? "init" : "configure") : "migrate";
  const bothLine = old !== null && existing !== null ? `WARN both ${old.path} and ${rel} exist; ${rel} wins for each key it sets\n` : "";
  return { old, setupState, bothLine };
}

function main(config, argv) {
  const name = `${config.plugin}.yaml`;
  const opts = parseArgs(argv, Boolean(config.ref), Boolean(config.provenance));
  const root = resolveRepoRoot(opts.root);
  const { schema, keys, against } = loadSchemaAndAgainst(config);
  const check = (text) => validate(text, { keys, exactKeyNames: config.exactKeyNames, schemaKey: config.schemaKey, recording: Boolean(config.provenance) });
  const sha = opts.ref === null ? null : resolveGitRef(root, opts.ref);
  const { home, state } = resolveConventionHomeState(config, root, opts, sha);
  const rel = `${home}/${name}`;
  const indexRel = (state === "bound" || opts.home !== null) && home !== DEFAULT_HOME ? `${home}/${INDEX_NAME}` : null;
  if (opts.decline) return handleDeclineMode(config, root, home, state);

  const { wanted, defaulted, settings } = parseCliSettings(opts, keys, rel);
  const { existing, exitCode } = readExistingTarget(root, rel, opts, sha);
  if (exitCode !== null) return exitCode;

  const { old, setupState, bothLine } = resolveSetupState(config, opts, root, rel, existing);
  if (opts.state) {
    process.stderr.write(printable(bothLine));
    process.stdout.write(printable(`${setupState} ${old === null ? rel : old.path}\n`));
    return 0;
  }
  if (!opts.check && !settings.length && setupState !== "migrate") refuse("nothing to write; pass at least one <key>=<value>", 2);
  if (opts.check) return runCheckMode({ config, existing, rel, keys, against, check });

  return executeWriteFlow({ config, opts, root, home, state, rel, indexRel, name, schema, keys, against, check, wanted, defaulted, settings, existing, old, bothLine });
}
