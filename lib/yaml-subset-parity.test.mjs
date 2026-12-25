import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "./test-tmp.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const { flatten } = await import("./setup-apply.mjs");
const { parse: parseMjs } = await import("./yaml-subset.mjs");

function probePython3() {
  const probe = spawnSync(
    "python3",
    ["-I", "-c", "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)"],
    {
      encoding: "utf8",
    },
  );
  if (probe.error?.code === "ENOENT") return "python3 not found on PATH";
  if (probe.error) return `python3 unavailable: ${probe.error.message}`;
  if (probe.status !== 0) return "python3 3.10+ required for yaml_subset.py";
  return false;
}

const pythonSkipReason = probePython3();
if (pythonSkipReason)
  console.error(`yaml-subset-parity: skipping python3 leg: ${pythonSkipReason}`);
const PY_DRIVER = `
import contextlib, io, json, sys, traceback
sys.path.insert(0, sys.argv[1])
import yaml_subset
results = []
for path in sys.argv[2:]:
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            status = yaml_subset.main([path])
        except Exception:
            traceback.print_exc()
            status = 1
    results.append({"status": status, "stdout": out.getvalue(), "stderr": err.getvalue()})
print(json.dumps(results))
`;

function writeCases(texts) {
  const dir = tempDir("yaml-subset-parity-py-");
  return texts.map((text, i) => {
    const file = join(dir, `case-${i}.yaml`);
    writeFileSync(file, text, "utf8");
    return file;
  });
}

function pythonResults(files) {
  const r = spawnSync("python3", ["-I", "-c", PY_DRIVER, HERE, ...files], { encoding: "utf8" });
  assert.equal(r.status, 0, `the python3 driver failed: ${r.stderr}`);
  return JSON.parse(r.stdout);
}

function pythonOutcome({ status, stdout, stderr }) {
  if (status !== 0) return { accepted: false, out: stderr.trim() };
  return { accepted: true, out: JSON.parse(stdout) };
}

function mjs(text) {
  try {
    return { accepted: true, out: JSON.parse(JSON.stringify(parseMjs(text))) };
  } catch (err) {
    return { accepted: false, out: err.message };
  }
}

function awk(text) {
  const r = spawnSync("awk", ["-f", join(HERE, "yaml-subset.awk")], {
    input: text,
    encoding: "utf8",
    env: { ...process.env, LC_ALL: "C" },
  });
  if (r.status !== 0)
    return { accepted: false, out: r.stdout.split("\n").find((l) => l.startsWith("error\t")) };
  return { accepted: true, out: r.stdout.split("\n").filter(Boolean) };
}

function adapter(text) {
  const r = flatten(text);
  if (r.error) return { accepted: false, out: r.error };
  return { accepted: true, out: r.records.map((x) => `${x.path}\t${x.value}`) };
}

const accepted = {
  "typed scalars keep their source text":
    "a: 1.0\nb: 075\nc: 1e3\nd: True\ne: 9007199254740993\nf: -0\n",
  "null, ~ and an empty value": "a: null\nb: ~\nc:\nd: Null\n",
  "quoted scalars and an empty quoted string":
    'a: "x y"\nb: \'it\'\'s\'\nc: ""\nd: \'\'\ne: "a\\tb\\\\c\\/d\\"e"\n',
  "a double-quoted \\n is kept as written": 'a: "v\\ny"\n"k\\nx": 1\n',
  "quoted keys holding a space or $": "\"a b\": 1\n'$schema': x\n",
  "nested maps": "a:\n  b:\n    c: 1\n  d: 2\ne: 3\n",
  "a sequence at the parent's indent": "a:\n- x\n- y\n",
  "sequences of scalars and maps": 'l:\n  - 1\n  - k: v\n    z: 2\n  -\n  - ""\n',
  "a nested map under a dash-line key": "l:\n  - k:\n      m: 1\n    n: 2\n",
  "flow sequences of scalars": "a: [1, \"b, c\", 'd''e', ~]\nb: []\nc: [ ]\n",
  "flow sequence holding a quoted colon-space": 'labels: ["needs: triage"]\n',
  "comments and blank lines": '# head\na: 1 # trailing\n\nb: "#not" # c\nc: x#y\n',
  "Unicode line separators inside a comment": "a: 1 # x\u0085y: 2\u2028z: 3\nb: 2\n",
  "an apostrophe inside a plain value": "a: don't\nb: x 'y'\n",
  "a colon without a following space": "a: http://x\nb: a:b\n",
  "CRLF line endings": "a: 1\r\nb:\r\n  c: 2\r\n",
  "a byte-order mark": "\ufeffa: 1\n",
  "a uniform base indent": "  a: 1\n  b:\n    c: 2\n",
  "an empty document": "",
  "a comment-only document": "# nothing\n\n",
  "the same key under two parents": "a:\n  k: 1\nb:\n  k: 2\n",
  "the same key in two sequence items": "l:\n  - k: 1\n  - k: 2\n",
  "blanks before a quoted key's colon": '"phase_order" : composed\n\'k\'\t: v\nl:\n  - "m" : 1\n',
  "a sequence item ending in a colon after a key awk does not read": "l:\n  - a/b:\n",
  "a sequence item whose would-be key holds a space": "l:\n  - Steps to run:\n",
  "a sequence item whose would-be key holds a dot": "l:\n  - a.b:\n",
  "a sequence item whose would-be key holds a dollar": "l:\n  - $x:\n",
};

const rejected = {
  "a plain value holding `: `": "pre_confirmed_label: needs: triage\n",
  "a plain key holding a space": "a b: c\n",
  "a plain key holding $": "$schema: x\n",
  "a plain key holding a dot": "a.b: c\n",
  "a quoted key holding a dot": "'c.d': 2\n",
  "a quoted key holding a tab": '"a\\tb": 1\n',
  "an empty quoted key": '"": 1\n',
  "a quoted key holding a dot in a sequence item": 'l:\n  - "x.y": 1\n',
  "a duplicate key": "a: 1\na: 2\n",
  "a duplicate nested key": "m:\n  k: 1\n  k: 2\n",
  "an unknown escape": 'a: "\\q"\n',
  "a nested flow sequence": "a: [[1, 2]]\n",
  "a % directive": "%YAML 1.2\na: 1\n",
  "a sequence-item map indented past its dash column + 2": "l:\n  - a: 1\n      b: 2\n",
  "a flow mapping": "a: {b: 1}\n",
  "a document start marker": "---\na: 1\n",
  "a document end marker": "a: 1\n...\n",
  "a tab indent": "a:\n\tb: 1\n",
  "an anchor": "a: &x 1\n",
  "an alias": "a: *x\n",
  "a tag": "a: !t 1\n",
  "a block scalar": "a: |\n  x\n",
  "an unterminated quote": 'a: "x\n',
  "an unterminated flow sequence": "a: [1, 2\n",
  "an over-indented key": "a: 1\n   b: 2\n",
  "a line that is no mapping entry": "a: 1\njust text\n",
  "text after a double-quoted value": 'pre_confirmed_label: "needs" "triage"\n',
  "text after a single-quoted value": "a: 'x' 'y'\n",
  "text after a quoted flow item": 'a: ["x" "y"]\n',
  "text after a quoted sequence item": 'l:\n  - "x" "y"\n',
  "a root sequence": "# c\n- a\n",
  "a sequence nested on one line": "l:\n  - - a\n",
  "a plain key holding /": "a/b: 1\n",
  "a plain key holding a non-ASCII letter": "\u00e9: 1\n",
};

for (const [name, text] of Object.entries(accepted)) {
  test(`both accept, with the same records: ${name}`, () => {
    const a = awk(text);
    const m = adapter(text);
    assert.equal(a.accepted, true, `awk refused: ${a.out}`);
    assert.equal(m.accepted, true, `the adapter refused: ${m.out}`);
    assert.deepEqual(m.out, a.out);
  });
}

for (const [name, text] of Object.entries(rejected)) {
  test(`both reject: ${name}`, () => {
    const a = awk(text);
    const m = adapter(text);
    assert.equal(a.accepted, false, `awk accepted: ${JSON.stringify(a.out)}`);
    assert.equal(m.accepted, false, `the adapter accepted: ${JSON.stringify(m.out)}`);
    assert.equal(
      m.out.split(":")[0],
      `line ${a.out.split("\t")[1]}`,
      `different lines: ${m.out} vs ${a.out}`,
    );
  });
}

const pythonCases = [...Object.entries(accepted), ...Object.entries(rejected)];
const pythonFiles = pythonSkipReason ? [] : writeCases(pythonCases.map(([, text]) => text));
const pythonRuns = pythonSkipReason ? [] : pythonResults(pythonFiles);

for (const [i, [name, text]] of pythonCases.entries()) {
  test(`python3 matches yaml-subset.mjs: ${name}`, { skip: pythonSkipReason }, () => {
    const js = mjs(text);
    const py = pythonOutcome(pythonRuns[i]);
    assert.equal(
      py.accepted,
      js.accepted,
      `accepted mismatch: py=${JSON.stringify(py.out)} vs mjs=${JSON.stringify(js.out)}`,
    );
    if (js.accepted) {
      assert.deepEqual(py.out, js.out);
    } else {
      const wantLine = js.out.split(":")[0];
      assert.ok(py.out.includes(`${wantLine}:`), `different lines: ${py.out} vs ${js.out}`);
    }
  });
}

test("the yaml_subset.py command prints and exits as its main() does", {
  skip: pythonSkipReason,
}, () => {
  for (const i of [0, pythonCases.length - 1]) {
    const { status, stdout, stderr } = spawnSync(
      "python3",
      ["-I", join(HERE, "yaml_subset.py"), pythonFiles[i]],
      { encoding: "utf8" },
    );
    assert.deepEqual(
      { status, stdout: stdout.replaceAll("\r\n", "\n"), stderr: stderr.replaceAll("\r\n", "\n") },
      pythonRuns[i],
      pythonCases[i][0],
    );
  }
});
