#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, isAbsolute, join, posix } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const USAGE = `usage: check.mjs [<guidance dir>]
Checks a guidance dir: the standards reader reads its README.md index from a copy,
then check runs its own rules over the rows the reader keeps and the topic files.
With no argument, the dir is guidance_dir in docs/conventions/standards.yaml at the git top level.
Findings go to stdout, one per line: <file>:<line>: <rule>: <message>.
Exit codes: 0 clean, 1 findings, 2 usage, unreadable input or a reader run failure.`;
const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));
const LOCAL_READER = join(SCRIPT_DIR, "org-standards.sh");
const READER = existsSync(LOCAL_READER)
  ? LOCAL_READER
  : join(SCRIPT_DIR, "..", "..", "..", "lib", "org-standards.sh");
const INDEX = "README.md";
const MAX_LINES = 200;
const ID = /^[a-z0-9]+(-[a-z0-9]+)*\.[a-z0-9]+(-[a-z0-9]+)*$/;
const NO_USABLE_INDEX = 5;

class UsageError extends Error {}

export function runReader(dir) {
  const root = realpathSync(mkdtempSync(join(tmpdir(), "eg-check-reader-")));
  try {
    const copy = join(root, "guidance");
    cpSync(realpathSync(dir), copy, { recursive: true, verbatimSymlinks: true });
    mkdirSync(join(root, "docs", "conventions"), { recursive: true });
    writeFileSync(join(root, "docs", "conventions", "standards.yaml"), "guidance_dir: guidance\n");
    const r = spawnSync("bash", [READER, "guidance"], {
      cwd: root,
      encoding: "utf8",
      env: { ...process.env, STANDARDS_DIR: root, ORG_STANDARDS_CACHE: join(root, ".cache") },
    });
    if (r.error)
      throw new UsageError(`cannot run the standards reader with bash: ${r.error.message}`);
    const back = (s) => s.replaceAll(copy, dir).replaceAll(root, dir);
    const notes = r.stderr
      .split("\n")
      .filter((l) => l.startsWith("org-standards: "))
      .map((l) => {
        const text = l.slice("org-standards: ".length);
        const m =
          text.startsWith(`${copy}/${INDEX}:`) &&
          /^:(?:(\d+):)? ([\s\S]*)$/.exec(text.slice(`${copy}/${INDEX}`.length));
        return m
          ? { line: Number(m[1] ?? 1), message: back(m[2]) }
          : { line: 1, message: back(text) };
      });
    if (r.status !== 0) return { notes, keptRows: [], exitCode: r.status };
    const keptRows = readFileSync(r.stdout.trim(), "utf8")
      .split("\n")
      .flatMap((l) => {
        const m = /^\| (\S+) \| .* \| (\/.*) \|$/s.exec(l);
        return m ? [{ id: m[1], file: posix.relative(copy, m[2]) }] : [];
      });
    return { notes, keptRows, exitCode: 0 };
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

function sourceLines(dir, keptRows, notes) {
  const dropped = new Set(notes.map((n) => n.line));
  const candidates = readFileSync(join(dir, INDEX), "utf8")
    .split("\n")
    .map((text, i) => ({
      first: text.split("|")[1]?.trim(),
      line: i + 1,
      piped: text.includes("|"),
    }))
    .filter((c) => c.piped && !dropped.has(c.line));
  let at = 0;
  return keptRows.map((row) => {
    while (at < candidates.length && candidates[at].first !== row.id) at++;
    return { ...row, line: candidates[at++]?.line ?? 1 };
  });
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
  for (const rel of topicFiles(dir).sort((a, b) => (a < b ? -1 : a > b ? 1 : 0))) {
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

function idShape({ rows }) {
  return rows
    .filter((r) => !ID.test(r.id))
    .map((r) => ({
      file: INDEX,
      line: r.line,
      rule: "id-shape",
      message: `${r.id} is not area.topic (lowercase kebab-case parts)`,
    }));
}

function listedTwice(rule, field) {
  return ({ rows }) => {
    const seen = new Map();
    return rows.flatMap((r) => {
      const first = seen.get(r[field]);
      if (!first) seen.set(r[field], r);
      return first
        ? [
            {
              file: INDEX,
              line: r.line,
              rule,
              message: `${r[field]} is also listed at line ${first.line}`,
            },
          ]
        : [];
    });
  };
}

function missingFile({ dir, rows }) {
  return rows.flatMap((r) => {
    const path = join(dir, r.file);
    if (!existsSync(path))
      return [
        { file: INDEX, line: r.line, rule: "missing-file", message: `${r.file} does not exist` },
      ];
    return statSync(path).isFile()
      ? []
      : [{ file: INDEX, line: r.line, rule: "missing-file", message: `${r.file} is not a file` }];
  });
}

function fileUnlisted({ rows, topics }) {
  const listed = new Set(rows.map((r) => r.file));
  return [...topics.keys()]
    .filter((f) => !listed.has(f))
    .map((f) => ({ file: f, line: 1, rule: "file-unlisted", message: `no index row lists ${f}` }));
}

function frontmatter({ topics }) {
  return [...topics]
    .filter(([, lines]) => lines[0]?.trim() === "---")
    .map(([file]) => ({
      file,
      line: 1,
      rule: "frontmatter",
      message: "a topic file holds no frontmatter",
    }));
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
      .map((p) => ({
        file: p.file,
        line: p.line,
        rule: "position-in-two-files",
        message: `also in ${first.file}:${first.line}`,
      }));
  });
}

const RULES = [
  idShape,
  listedTwice("duplicate-id", "id"),
  listedTwice("file-listed-twice", "file"),
  missingFile,
  fileUnlisted,
  frontmatter,
  tooLong,
  positionInTwoFiles,
];

export function check(dir, reader = runReader) {
  if (!existsSync(join(dir, INDEX)))
    throw new UsageError(`no guidance index: ${join(dir, INDEX)} does not exist`);
  const { notes, keptRows, exitCode } = reader(dir);
  if (exitCode !== 0 && exitCode !== NO_USABLE_INDEX) {
    throw new UsageError(
      `the standards reader failed (exit ${exitCode}):${notes.map((n) => `\n${n.message}`).join("")}`,
    );
  }
  const readerFindings = notes.map((n) => ({
    file: INDEX,
    line: n.line,
    rule: "reader",
    message: n.message,
  }));
  if (exitCode === NO_USABLE_INDEX && !readerFindings.length) {
    readerFindings.push({
      file: INDEX,
      line: 1,
      rule: "reader",
      message: "the standards reader found no usable index and gave no reason",
    });
  }
  const topics = readTopics(dir);
  const model = {
    dir,
    rows: sourceLines(dir, keptRows, notes),
    topics,
    positions: readPositions(topics),
  };
  if (exitCode === NO_USABLE_INDEX) return { model, findings: readerFindings };
  return { model, findings: [...readerFindings, ...RULES.flatMap((rule) => rule(model))] };
}

function guidanceDirFromConventions(cwd) {
  const top = spawnSync("git", ["rev-parse", "--show-toplevel"], { cwd, encoding: "utf8" });
  const root = top.status === 0 ? top.stdout.trim() : cwd;
  const file = join(root, "docs", "conventions", "standards.yaml");
  const m =
    existsSync(file) &&
    /^guidance_dir:\s*["']?([^"'#\s]+)["']?\s*(#.*)?$/m.exec(readFileSync(file, "utf8"));
  if (!m) throw new UsageError(`no guidance dir given and no guidance_dir in ${file}\n${USAGE}`);
  return isAbsolute(m[1]) ? m[1] : join(root, m[1]);
}

export function main(
  argv,
  io = {
    out: (line) => process.stdout.write(`${line}\n`),
    err: (line) => process.stderr.write(`${line}\n`),
  },
  cwd = process.cwd(),
) {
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
    io.err(
      `check: ok (${new Set(model.rows.map((r) => r.id)).size} ids, ${model.topics.size} topic files)`,
    );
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

if (import.meta.url === pathToFileURL(process.argv[1]).href)
  process.exitCode = main(process.argv.slice(2));
