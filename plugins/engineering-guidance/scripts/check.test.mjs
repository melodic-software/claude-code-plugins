import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

const CHECK = join(dirname(fileURLToPath(import.meta.url)), "check.mjs");
const scratch = mkdtempSync(join(tmpdir(), "eg-check-"));
after(() => rmSync(scratch, { recursive: true, force: true }));
let count = 0;

const INDEX = `---
standards-contract: 1.2.0
---

# guidance

## Guidance index

| Surface | Applies when | File |
|---|---|---|
| design.testability | "this is hard to test", seams | design/testability.md |
| design.abstraction | leaky interfaces, deep versus shallow modules | design/abstraction.md |
`;
const TESTABILITY = `# Testability

## Design

- Treat testability as a primary lever of code quality.

## Build

- Inject the clock instead of calling the current time directly.
`;
const ABSTRACTION = `# Abstraction

## Design

- Prefer deep modules: a small interface over a large implementation.
`;

function guidanceDir(edit = (files) => files) {
  const dir = join(scratch, `guidance-${++count}`);
  const files = edit({
    "README.md": INDEX,
    "design/testability.md": TESTABILITY,
    "design/abstraction.md": ABSTRACTION,
  });
  for (const [path, text] of Object.entries(files)) {
    if (text === undefined) continue;
    mkdirSync(dirname(join(dir, path)), { recursive: true });
    writeFileSync(join(dir, path), text);
  }
  return dir;
}

function lines(n) {
  return `${Array.from({ length: n }, (_, i) => `line ${i + 1}`).join("\n")}\n`;
}

function run(args, cwd = scratch) {
  const r = spawnSync(process.execPath, [CHECK, ...args], { cwd, encoding: "utf8" });
  return { code: r.status, out: r.stdout.split("\n").filter(Boolean), err: r.stderr };
}

test("a clean guidance dir exits 0 with no findings", () => {
  const r = run([guidanceDir()]);
  assert.equal(r.code, 0, r.err);
  assert.deepEqual(r.out, []);
});

test("an id listed twice is reported at its second row", () => {
  const dir = guidanceDir((f) => ({
    ...f,
    "README.md": `${INDEX}| design.testability | seams again | design/extra.md |\n`,
    "design/extra.md": "# Extra\n\n## Build\n\n- Keep test doubles at unmanaged boundaries.\n",
  }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: duplicate-id: design.testability is also listed at line 11`]);
});

test("a file listed on two rows is reported at its second row", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": `${INDEX}| design.seams | seams | design/testability.md |\n` }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: file-listed-twice: design/testability.md is also listed at line 11`]);
});

test("a row whose file is absent is reported at that row", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": `${INDEX}| design.gone | anything | design/gone.md |\n` }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: missing-file: design/gone.md does not exist`]);
});

test("a topic file with frontmatter is reported at line 1", () => {
  const dir = guidanceDir((f) => ({ ...f, "design/testability.md": `---\ntitle: Testability\n---\n${TESTABILITY}` }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "design/testability.md")}:1: frontmatter: a topic file holds no frontmatter`]);
});

test("a 201-line topic file is reported at line 201 and a 200-line one passes", () => {
  const long = guidanceDir((f) => ({ ...f, "design/abstraction.md": lines(201) }));
  const r = run([long]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(long, "design/abstraction.md")}:201: too-long: 201 lines, over the 200-line budget`]);
  const atLimit = run([guidanceDir((f) => ({ ...f, "design/abstraction.md": lines(200) }))]);
  assert.equal(atLimit.code, 0, atLimit.out.join("\n"));
});

test("a position held by two files is reported in the later file, whatever its case or final period", () => {
  const dir = guidanceDir((f) => ({
    ...f,
    "design/abstraction.md": `${ABSTRACTION}\n## Build\n\n- inject the clock  instead of calling the current time directly\n`,
  }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [
    `${join(dir, "design/testability.md")}:9: position-in-two-files: also in design/abstraction.md:9`,
  ]);
});

test("a position repeated inside one file is not a two-file finding", () => {
  const dir = guidanceDir((f) => ({ ...f, "design/testability.md": `${TESTABILITY}\n## Review\n\n- Inject the clock instead of calling the current time directly.\n` }));
  assert.equal(run([dir]).code, 0);
});

test("an id not shaped area.topic is reported at its row", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("| design.abstraction |", "| abstraction |") }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:12: id-shape: abstraction is not area.topic (lowercase kebab-case parts)`]);
});

test("a topic file no row lists is reported at line 1", () => {
  const dir = guidanceDir((f) => ({ ...f, "design/stray.md": "# Stray\n\n## Build\n\n- A position nobody indexed.\n" }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "design/stray.md")}:1: file-unlisted: no index row lists design/stray.md`]);
});

test("an index without standards-contract frontmatter is reported at line 1", () => {
  const noFrontmatter = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace(/^---\nstandards-contract: 1\.2\.0\n---\n/, "") }));
  const r = run([noFrontmatter]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(noFrontmatter, "README.md")}:1: index-frontmatter: the index needs frontmatter with a standards-contract key`]);
  const noKey = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("standards-contract: 1.2.0", "kind: guidance") }));
  assert.equal(run([noKey]).code, 1);
});

test("a File cell written as a code span resolves like a bare path", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("| design/abstraction.md |", "| `design/abstraction.md` |") }));
  const r = run([dir]);
  assert.equal(r.code, 0, r.out.join("\n"));
});

test("a row the reader would drop is reported at its line, not thrown", () => {
  for (const [row, why] of [
    ["| design.x | two cells |", "has 2 cells, not 3"],
    ["| design.x | a | design/testability.md | extra |", "has 4 cells, not 3"],
    ["| design.x | a \\| b | design/testability.md |", "holds an escaped \\|"],
  ]) {
    const dir = guidanceDir((f) => ({ ...f, "README.md": `${INDEX}${row}\n` }));
    const r = run([dir]);
    assert.equal(r.code, 1, r.err);
    assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: bad-row: the reader drops this row: it ${why}`]);
  }
});

test("a File the reader refuses is reported at its row", () => {
  const dir = guidanceDir((f) => ({
    ...f,
    "README.md": `${INDEX}| design.up | outside | ../shared/x.md |\n`,
    "../shared/x.md": "# Outside\n",
  }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: bad-path: ../shared/x.md has a '..' segment; the reader drops this row`]);
});

test("index frontmatter follows the reader: CRLF fails, a missing closing fence passes", () => {
  const crlf = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace(/\n/g, "\r\n") }));
  assert.deepEqual(run([crlf]).out, [`${join(crlf, "README.md")}:1: index-frontmatter: the index needs frontmatter with a standards-contract key`]);
  const unclosed = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("standards-contract: 1.2.0\n---\n", "standards-contract: 1.2.0\n") }));
  assert.equal(run([unclosed]).code, 0, run([unclosed]).out.join("\n"));
});

test("a pipe line that is not a row is reported, and the rows after it still load", () => {
  const dir = guidanceDir((f) => ({
    ...f,
    "README.md": INDEX.replace("| design.abstraction |", "note | not a row\n| design.abstraction |"),
  }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:12: bad-row: the reader drops this row: it does not start and end with | at column 0`]);
});

test("an empty File cell, or an empty code span, is a path the reader refuses", () => {
  for (const [cell, why] of [["", "is empty"], ["``", "is not a relative forward-slash path"]]) {
    const dir = guidanceDir((f) => ({ ...f, "README.md": `${INDEX}| design.none | nothing | ${cell} |\n` }));
    const r = run([dir]);
    assert.equal(r.code, 1, r.err);
    assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: bad-path: ${cell} ${why}; the reader drops this row`]);
  }
});

test("the header matches in any letter case, as the reader matches it", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("| Surface | Applies when | File |", "| surface | applies when | file |") }));
  assert.equal(run([dir]).code, 0);
});

test("a malformed line between the header and its separator drops only that line", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("|---|---|---|", "| stray |\n|---|---|---|") }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:10: bad-row: the reader drops this row: it has 1 cells, not 3`]);
});

test("an empty or malformed standards-contract version is reported, as the reader refuses the index", () => {
  for (const version of ["", "1.2 beta"]) {
    const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("standards-contract: 1.2.0", `standards-contract: ${version}`) }));
    const r = run([dir]);
    assert.equal(r.code, 1);
    assert.deepEqual(r.out, [`${join(dir, "README.md")}:2: index-version: standards-contract ${version} is not a version`]);
  }
});

test("a unit-separator byte or non-breaking-space padding is what the reader drops", () => {
  const us = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("deep versus shallow", "deep \u001f shallow") }));
  assert.deepEqual(run([us]).out, [
    `${join(us, "README.md")}:12: bad-row: the reader drops this row: it holds a unit-separator byte`,
    `${join(us, "design/abstraction.md")}:1: file-unlisted: no index row lists design/abstraction.md`,
  ]);
  const nbsp = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("| design/abstraction.md |", "| design/abstraction.md |") }));
  assert.equal(run([nbsp]).code, 1);
});

test("a line separator inside a cell is ordinary text, as it is to the reader", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("deep versus shallow", "deep shallow") }));
  assert.equal(run([dir]).code, 0, run([dir]).out.join("\n"));
});

test("a File written with a leading ./ is the same topic file", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("| design/abstraction.md |", "| ./design/abstraction.md |") }));
  assert.equal(run([dir]).code, 0, run([dir]).out.join("\n"));
});

test("the version value is read as the reader reads it: nested quotes strip in turn, only ASCII blanks trim", () => {
  const nested = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("standards-contract: 1.2.0", `standards-contract: "'1.2.0'"`) }));
  assert.equal(run([nested]).code, 0, run([nested]).out.join("\n"));
  const nbsp = guidanceDir((f) => ({ ...f, "README.md": INDEX.replace("standards-contract: 1.2.0", "standards-contract: 1.2.0 ") }));
  assert.equal(run([nbsp]).code, 1);
});

test("a File that names a directory is a missing file, not a topic", () => {
  const dir = guidanceDir((f) => ({ ...f, "README.md": `${INDEX}| design.folder | a folder | design |\n` }));
  const r = run([dir]);
  assert.equal(r.code, 1);
  assert.deepEqual(r.out, [`${join(dir, "README.md")}:13: missing-file: design is not a file`]);
});

test("a dir with no index is a usage error, exit 2, nothing on stdout", () => {
  const r = run([guidanceDir((f) => ({ ...f, "README.md": undefined }))]);
  assert.equal(r.code, 2);
  assert.deepEqual(r.out, []);
  assert.match(r.err, /README\.md/);
});

test("with no argument the dir comes from guidance_dir in docs/conventions/standards.yaml", () => {
  const repo = join(scratch, `repo-${++count}`);
  const dir = guidanceDir();
  mkdirSync(join(repo, "docs/conventions"), { recursive: true });
  writeFileSync(join(repo, "docs/conventions/standards.yaml"), `standards_dir: standards\nguidance_dir: "${dir}"\n`);
  assert.equal(run([], repo).code, 0);
  const bare = join(scratch, `repo-${++count}`);
  mkdirSync(bare);
  const none = run([], bare);
  assert.equal(none.code, 2);
  assert.match(none.err, /guidance_dir/);
});
