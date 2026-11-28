#!/usr/bin/env node
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { isAbsolute, join, posix } from "node:path";
import { pathToFileURL } from "node:url";

const USAGE = `usage: check.mjs [<guidance dir>]
Checks a guidance dir: its README.md index and the topic files it lists.
With no argument, the dir is guidance_dir in ./docs/conventions/standards.yaml.
Findings go to stdout, one per line: <file>:<line>: <rule>: <message>.
Exit codes: 0 clean, 1 findings, 2 usage or unreadable input.`;
const HEADER = ["Surface", "Applies when", "File"];

class UsageError extends Error {}

const trimBlank = (s) => s.replace(/^[ \t]+|[ \t]+$/g, "");

function cells(line) {
  return line.replace(/[ \t]+$/, "").slice(1, -1).split("|").map(trimBlank);
}

function readIndex(dir) {
  const path = join(dir, INDEX);
  if (!existsSync(path)) throw new UsageError(`no guidance index: ${path} does not exist`);
  const raw = readFileSync(path, "utf8").split("\n");
  const ids = new Map();
  const dropped = [];
  let state = 0;
  let sawHeader = false;
  raw.forEach((rawLine, i) => {
    const text = rawLine.replace(/\r/g, "");
    const line = i + 1;
    if (!text.includes("|")) return void (state = 0);
    const why = rowProblem(text);
    const drop = (reason) => dropped.push({ file: INDEX, line, rule: "bad-row", message: `the reader drops this row: it ${reason}` });
    if (why) return void drop(why);
    const c = cells(text);
    if (state === 0) {
      if (c.map((x) => x.toLowerCase()).join("|") !== HEADER.join("|").toLowerCase()) return void drop("is not inside the index table");
      state = 1;
      sawHeader = true;
      return;
    }
    if (state === 1) {
      if (c.every((x) => /^:?-+:?$/.test(x))) return void (state = 2);
      state = 0;
      return void drop("is not inside the index table");
    }
    const [id, , cell] = c;
    const file = trimBlank(/^`[^`]+`$/.test(cell) ? cell.slice(1, -1) : cell);
    const bad = file === "" ? "is empty" : pathProblem(file);
    if (bad) {
      dropped.push({ file: INDEX, line, rule: "bad-path", message: `${cell} ${bad}; the reader drops this row` });
      return;
    }
    ids.set(id, [...(ids.get(id) ?? []), { id, file: posix.normalize(file), line }]);
  });
  if (!sawHeader) throw new UsageError(`${path}: no index table with the header | ${HEADER.join(" | ")} |`);
  return { ids, dropped, hasContract: hasContractFrontmatter(raw), version: contractVersion(raw) };
}

function contractVersion(raw) {
  const i = raw.findIndex((l) => l.startsWith("standards-contract:"));
  if (i < 0) return null;
  const value = raw[i]
    .slice("standards-contract:".length)
    .replace(/^[ \t\v\f\r]+/, "")
    .replace(/[ \t\v\f\r]#[\s\S]*$/, "")
    .replace(/[ \t\v\f\r]+$/, "")
    .replace(/^"([\s\S]*)"$/, "$1")
    .replace(/^'([\s\S]*)'$/, "$1");
  return { value, line: i + 1 };
}

function rowProblem(line) {
  if (!/^\|[\s\S]*\|[ \t]*$/.test(line)) return "does not start and end with | at column 0";
  if (line.includes("\\|")) return "holds an escaped \\|";
  if (line.includes("\u001f")) return "holds a unit-separator byte";
  const n = cells(line).length;
  return n === 3 ? "" : `has ${n} cells, not 3`;
}

function pathProblem(path) {
  if (path.startsWith("/")) return "is absolute";
  if (path.split("/").some((s) => s.trim() === "..")) return "has a '..' segment";
  return /^[A-Za-z0-9._@+/ -]*$/.test(path) ? "" : "is not a relative forward-slash path";
}

function hasContractFrontmatter(raw) {
  if (raw[0] !== "---") return false;
  for (const l of raw.slice(1)) {
    if (l === "---") return false;
    if (l.startsWith("standards-contract:")) return true;
  }
  return false;
}

function topicFiles(dir, sub = "") {
  return readdirSync(join(dir, sub), { withFileTypes: true }).flatMap((e) => {
    const rel = sub ? `${sub}/${e.name}` : e.name;
    if (e.name.startsWith(".")) return [];
    if (e.isDirectory()) return topicFiles(dir, rel);
    return e.isFile() && e.name.endsWith(".md") && rel !== INDEX ? [rel] : [];
  });
}

function readTopics(dir) {
  const topics = new Map();
  for (const rel of topicFiles(dir).sort()) {
    const lines = readFileSync(join(dir, rel), "utf8").split(/\r?\n/);
    if (lines.at(-1) === "") lines.pop();
    topics.set(rel, lines);
  }
  return topics;
}

function normalize(position) {
  return position.toLowerCase().replace(/\s+/g, " ").trim().replace(/\.$/, "");
}

function readPositions(topics) {
  const positions = new Map();
  for (const [file, lines] of topics) {
    let fenced = false;
    lines.forEach((l, i) => {
      if (/^\s*(```|~~~)/.test(l)) fenced = !fenced;
      const m = !fenced && /^\s*[-*]\s+(\S.*)$/.exec(l);
      if (!m) return;
      const key = normalize(m[1]);
      positions.set(key, [...(positions.get(key) ?? []), { file, line: i + 1 }]);
    });
  }
  return positions;
}

const INDEX = "README.md";
const MAX_LINES = 200;
const ID = /^[a-z0-9]+(-[a-z0-9]+)*\.[a-z0-9]+(-[a-z0-9]+)*$/;
const rows = ({ ids }) => [...ids.values()].flat().sort((a, b) => a.line - b.line);

const droppedRows = ({ dropped }) => dropped;

function indexFrontmatter({ hasContract }) {
  return hasContract
    ? []
    : [{ file: INDEX, line: 1, rule: "index-frontmatter", message: "the index needs frontmatter with a standards-contract key" }];
}

function indexVersion({ hasContract, version }) {
  return hasContract && !/^[0-9A-Za-z.+-]+$/.test(version.value)
    ? [{ file: INDEX, line: version.line, rule: "index-version", message: `standards-contract ${version.value} is not a version` }]
    : [];
}

function idShape(model) {
  return rows(model)
    .filter((r) => !ID.test(r.id))
    .map((r) => ({ file: INDEX, line: r.line, rule: "id-shape", message: `${r.id} is not area.topic (lowercase kebab-case parts)` }));
}

function duplicateId({ ids }) {
  return [...ids.values()].flatMap(([first, ...rest]) =>
    rest.map((r) => ({ file: INDEX, line: r.line, rule: "duplicate-id", message: `${r.id} is also listed at line ${first.line}` })),
  );
}

function fileListedTwice(model) {
  const seen = new Map();
  return rows(model).flatMap((r) => {
    const first = seen.get(r.file);
    if (!first) seen.set(r.file, r);
    return first ? [{ file: INDEX, line: r.line, rule: "file-listed-twice", message: `${r.file} is also listed at line ${first.line}` }] : [];
  });
}

function missingFile(model) {
  return rows(model).flatMap((r) => {
    const path = join(model.dir, r.file);
    if (!existsSync(path)) return [{ file: INDEX, line: r.line, rule: "missing-file", message: `${r.file} does not exist` }];
    return statSync(path).isFile() ? [] : [{ file: INDEX, line: r.line, rule: "missing-file", message: `${r.file} is not a file` }];
  });
}

function fileUnlisted(model) {
  const listed = new Set(rows(model).map((r) => r.file));
  return [...model.topics.keys()]
    .filter((f) => !listed.has(f))
    .map((f) => ({ file: f, line: 1, rule: "file-unlisted", message: `no index row lists ${f}` }));
}

function frontmatter({ topics }) {
  return [...topics]
    .filter(([, lines]) => lines[0]?.trim() === "---")
    .map(([file]) => ({ file, line: 1, rule: "frontmatter", message: "a topic file holds no frontmatter" }));
}

function tooLong({ topics }) {
  return [...topics]
    .filter(([, lines]) => lines.length > MAX_LINES)
    .map(([file, lines]) => ({
      file,
      line: MAX_LINES + 1,
      rule: "too-long",
      message: `${lines.length} lines, over the ${MAX_LINES}-line budget`,
    }));
}

function positionInTwoFiles({ positions }) {
  return [...positions.values()].flatMap((held) => {
    const first = held[0];
    return held
      .filter((p) => p.file !== first.file)
      .map((p) => ({ file: p.file, line: p.line, rule: "position-in-two-files", message: `also in ${first.file}:${first.line}` }));
  });
}

export const RULES = [indexFrontmatter, indexVersion, droppedRows, idShape, duplicateId, fileListedTwice, missingFile, fileUnlisted, frontmatter, tooLong, positionInTwoFiles];

export function check(dir) {
  const model = { dir, ...readIndex(dir), topics: readTopics(dir) };
  model.positions = readPositions(model.topics);
  return { model, findings: RULES.flatMap((rule) => rule(model)) };
}

function guidanceDirFromConventions(cwd) {
  const file = join(cwd, "docs", "conventions", "standards.yaml");
  const m = existsSync(file) && /^guidance_dir:\s*["']?([^"'#\s]+)["']?\s*(#.*)?$/m.exec(readFileSync(file, "utf8"));
  if (!m) throw new UsageError(`no guidance dir given and no guidance_dir in ${file}\n${USAGE}`);
  return isAbsolute(m[1]) ? m[1] : join(cwd, m[1]);
}

export function main(argv, io = { out: console.log, err: console.error }, cwd = process.cwd()) {
  try {
    if (argv.includes("--help") || argv.includes("-h")) {
      io.out(USAGE);
      return 0;
    }
    if (argv.length > 1 || argv[0]?.startsWith("-")) throw new UsageError(USAGE);
    const dir = argv[0] ?? guidanceDirFromConventions(cwd);
    const { model, findings } = check(dir);
    for (const f of findings) io.out(`${join(dir, f.file)}:${f.line}: ${f.rule}: ${f.message}`);
    if (findings.length) return 1;
    io.err(`check: ok (${model.ids.size} ids, ${model.topics.size} topic files)`);
    return 0;
  } catch (e) {
    if (e instanceof UsageError) {
      io.err(`check: ${e.message}`);
      return 2;
    }
    io.err(`check: cannot read the guidance dir: ${e.stack ?? e}`);
    return 2;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) process.exitCode = main(process.argv.slice(2));
