import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, relative } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { deterministicSuite } from "./deterministic-suite.mjs";

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), "deterministic-suite.mjs");

function withPlugin(files, run) {
  const dir = mkdtempSync(join(tmpdir(), "det-suite-"));
  try {
    for (const [path, text] of Object.entries(files)) {
      mkdirSync(dirname(join(dir, path)), { recursive: true });
      writeFileSync(join(dir, path), text);
    }
    return run(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const SUITE = {
  "evals/regex-only/prompt.md": "Say hi.\n",
  "evals/regex-only/graders/says-hi.md": "---\ntype: regex\npattern: hi\n---\n",
  "evals/judged/prompt.md": "Explain.\n",
  "evals/judged/graders/clear.md": "---\ntype: llm\n---\nThe answer is clear.\n",
  "evals/listed/case.yaml":
    'schema_version: "1"\nname: listed\ngraders:\n  - {name: same, type: "baseline", baseline_file: b.md, criteria: x}\n',
  "evals/group/nested/prompt.md": "Use the tool.\n",
  "evals/group/nested/graders/used.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  "evals/mocks/server.json": "{}\n",
  "evals/results/old/aggregate-result.json": "{}\n",
};

test("only the cases with deterministic graders are copied, with the suite's other files", () => {
  withPlugin(SUITE, (dir) => {
    const { evalDir, kept, dropped } = deterministicSuite(dir, "evals-deterministic");
    assert.equal(evalDir, "evals");
    assert.deepEqual(kept, ["group/nested", "regex-only"]);
    assert.deepEqual(
      dropped.sort((a, b) => (a < b ? -1 : a > b ? 1 : 0)),
      ["judged", "listed"],
    );
    const out = join(dir, "evals-deterministic");
    assert.ok(existsSync(join(out, "regex-only/graders/says-hi.md")));
    assert.ok(existsSync(join(out, "group/nested/graders/used.md")));
    assert.ok(existsSync(join(out, "mocks/server.json")));
    assert.ok(!existsSync(join(out, "judged")));
    assert.ok(!existsSync(join(out, "listed")));
    assert.ok(!existsSync(join(out, "results")));
  });
});

const MIXED_YAML = [
  'schema_version: "1.1"',
  "name: mixed",
  "# graders below",
  "graders:",
  "  - name: says-hi",
  "    type: regex",
  "    pattern: hi",
  "",
  "  - name: kind",
  "    type: 'llm'",
  "    criteria: >-",
  "      The reply is kind.",
  "  - name: no-bash",
  "    type: tool_used",
  "    tool: Bash",
  "    max: 0",
  "# trailing comment",
  "runs: 2",
  "",
].join("\n");

const MIXED = {
  "evals/mixed/case.yaml": MIXED_YAML.replace(
    "    criteria: >-\n      The reply is kind.",
    '    criteria: "The reply is kind."',
  ),
  "evals/mixed/prompt.md": "Say hi.\n",
  "evals/mixed/samples/says-hi.json": "{}\n",
  "evals/mixed/samples/kind.json": "{}\n",
  "evals/md-mixed/prompt.md": "Use the tool.\n",
  "evals/md-mixed/graders/used.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  "evals/md-mixed/graders/judged.md": "---\ntype: llm\n---\nThe answer is clear.\n",
  "evals/yaml-judged-md-kept/case.yaml":
    'schema_version: "1"\nname: yaml-judged-md-kept\ngraders:\n  - name: kind\n    type: llm\n    criteria: x\nruns: 1\n',
  "evals/yaml-judged-md-kept/graders/used.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  "evals/flow/case.yaml":
    'schema_version: "1"\nname: flow\ngraders: [{name: a, type: regex, pattern: x}, {name: b, type: llm, criteria: y}]\n',
};

test("a mixed case keeps its deterministic graders and loses the paid ones and their samples", () => {
  withPlugin(MIXED, (dir) => {
    const warnings = [];
    const result = deterministicSuite(dir, "evals-deterministic", (line) => warnings.push(line));
    assert.deepEqual(result.kept, ["md-mixed", "mixed", "yaml-judged-md-kept"]);
    assert.deepEqual(result.dropped, ["flow"]);
    assert.deepEqual(result.stripped, {
      "md-mixed": ["judged"],
      mixed: ["kind"],
      "yaml-judged-md-kept": ["kind"],
    });
    const out = join(dir, "evals-deterministic");
    assert.equal(
      readFileSync(join(out, "mixed/case.yaml"), "utf8"),
      'schema_version: "1.1"\nname: mixed\n# graders below\ngraders:\n  - name: says-hi\n    type: regex\n    pattern: hi\n\n' +
        "  - name: no-bash\n    type: tool_used\n    tool: Bash\n    max: 0\n# trailing comment\nruns: 2\n",
    );
    assert.ok(existsSync(join(out, "mixed/samples/says-hi.json")));
    assert.ok(!existsSync(join(out, "mixed/samples/kind.json")));
    assert.ok(existsSync(join(out, "md-mixed/graders/used.md")));
    assert.ok(!existsSync(join(out, "md-mixed/graders/judged.md")));
    assert.equal(
      readFileSync(join(out, "yaml-judged-md-kept/case.yaml"), "utf8"),
      'schema_version: "1"\nname: yaml-judged-md-kept\nruns: 1\n',
    );
    assert.ok(!existsSync(join(out, "flow")));
    assert.equal(warnings.length, 1);
    assert.match(warnings[0], /^deterministic-suite: flow dropped: /);
  });
});

test("a cut the parser cannot confirm drops the case", () => {
  const anchored = MIXED_YAML.replace(
    "    criteria: >-\n      The reply is kind.",
    "    criteria: &kind The reply is kind.",
  );
  withPlugin({ "evals/anchor/case.yaml": anchored }, (dir) => {
    const warnings = [];
    const result = deterministicSuite(dir, "evals-deterministic", (line) => warnings.push(line));
    assert.deepEqual(result, { evalDir: "evals", kept: [], dropped: ["anchor"], stripped: {} });
    assert.match(warnings[0], /^deterministic-suite: anchor dropped: /);
  });
});

test("a case.yaml the parser refuses drops that case alone, with its own reason", () => {
  const refused = MIXED_YAML.replace("name: mixed", 'name: "mixed');
  withPlugin({ ...MIXED, "evals/refused/case.yaml": refused }, (dir) => {
    const warnings = [];
    const result = deterministicSuite(dir, "evals-deterministic", (line) => warnings.push(line));
    assert.deepEqual(result.kept, ["md-mixed", "mixed", "yaml-judged-md-kept"]);
    assert.deepEqual(result.dropped, ["flow", "refused"]);
    assert.deepEqual(result.stripped, {
      "md-mixed": ["judged"],
      mixed: ["kind"],
      "yaml-judged-md-kept": ["kind"],
    });
    assert.deepEqual(
      warnings.map((line) => line.split(": ", 2)[1]),
      ["flow dropped", "refused dropped"],
    );
    assert.match(warnings[1], /ParseError/);
  });
});

test("a cut through a block scalar the parser reads keeps the case without the paid grader", () => {
  withPlugin({ "evals/scalar/case.yaml": MIXED_YAML }, (dir) => {
    const result = deterministicSuite(dir, "evals-deterministic", () => {});
    assert.deepEqual(result, {
      evalDir: "evals",
      kept: ["scalar"],
      dropped: [],
      stripped: { scalar: ["kind"] },
    });
    const copied = readFileSync(join(dir, "evals-deterministic/scalar/case.yaml"), "utf8");
    assert.ok(!copied.includes("The reply is kind."), copied);
    assert.ok(copied.includes("name: no-bash"), copied);
  });
});

test("a paid grader named to leave the copy drops the case and deletes nothing outside it", () => {
  const escapeName = `${"../".repeat(3)}outside`;
  const files = {
    "evals/escape/case.yaml": MIXED_YAML.replace(
      "  - name: kind",
      `  - name: ${escapeName}`,
    ).replace("    criteria: >-\n      The reply is kind.", '    criteria: "The reply is kind."'),
    "evals/escape/prompt.md": "Say hi.\n",
    "outside.json": "{}\n",
  };
  withPlugin(files, (dir) => {
    const warnings = [];
    const result = deterministicSuite(dir, "evals-deterministic", (line) => warnings.push(line));
    assert.ok(existsSync(join(dir, "outside.json")), "the file outside the copy was deleted");
    assert.deepEqual(result, { evalDir: "evals", kept: [], dropped: ["escape"], stripped: {} });
    assert.match(warnings[0], /^deterministic-suite: escape dropped: .*\.\.\/\.\.\/\.\.\/outside/);
    assert.ok(!existsSync(join(dir, "evals-deterministic/escape")));
    for (const [path, text] of Object.entries(files)) {
      assert.equal(readFileSync(join(dir, path), "utf8"), text, path);
    }
  });
});

test("the source eval dir is left byte for byte", () => {
  withPlugin({ ...SUITE, ...MIXED }, (dir) => {
    deterministicSuite(dir, "evals-deterministic", () => {});
    for (const [path, text] of Object.entries({ ...SUITE, ...MIXED })) {
      assert.equal(readFileSync(join(dir, path), "utf8"), text, path);
    }
  });
});

test("the manifest's eval dir is read", () => {
  withPlugin(
    {
      ".claude-plugin/plugin.json": JSON.stringify({ name: "p", experimental: { evals: "suite" } }),
      "suite/one/prompt.md": "Hi.\n",
      "suite/one/graders/g.md": "---\ntype: file_exists\npath: x\n---\n",
    },
    (dir) => {
      assert.deepEqual(deterministicSuite(dir, "evals-deterministic"), {
        evalDir: "suite",
        kept: ["one"],
        dropped: [],
        stripped: {},
      });
    },
  );
});

test("the command prints the split as JSON and refuses a missing eval dir or a bad name", () => {
  withPlugin(SUITE, (dir) => {
    const ok = spawnSync(process.execPath, [SCRIPT, dir, "evals-deterministic"], {
      encoding: "utf8",
    });
    assert.equal(ok.status, 0, ok.stderr);
    assert.deepEqual(JSON.parse(ok.stdout).kept, ["group/nested", "regex-only"]);
    assert.equal(
      spawnSync(process.execPath, [SCRIPT, dir, "../x"], { encoding: "utf8" }).status,
      2,
    );
    assert.equal(
      spawnSync(process.execPath, [SCRIPT, dir, "evals"], { encoding: "utf8" }).status,
      2,
    );
    assert.equal(
      spawnSync(process.execPath, [SCRIPT, join(dir, "absent"), "evals-deterministic"], {
        encoding: "utf8",
      }).status,
      2,
    );
    assert.equal(readFileSync(join(dir, "evals/judged/prompt.md"), "utf8"), "Explain.\n");
  });
});

function snapshotTree(root) {
  const entries = {};
  const walk = (dir) => {
    for (const entry of readdirSync(dir, { withFileTypes: true }).sort((a, b) =>
      a.name.localeCompare(b.name),
    )) {
      const full = join(dir, entry.name);
      const rel = relative(root, full);
      if (entry.isDirectory()) {
        entries[`${rel}/`] = null;
        walk(full);
      } else {
        entries[rel] = readFileSync(full);
      }
    }
  };
  walk(root);
  return entries;
}

const SELECTION_SUITE = {
  ...SUITE,
  "evals/README.md": "Suite notes.\n",
  "evals/fixtures/sample.txt": "fixture\n",
  "evals/group/helper.txt": "group helper\n",
  "evals/group/other/prompt.md": "Unselected nested.\n",
  "evals/group/other/graders/g.md": "---\ntype: regex\npattern: ok\n---\n",
  "evals/renamed-dir/case.yaml":
    'schema_version: "1"\nname: alias-name\ngraders:\n  - name: says-ok\n    type: regex\n    pattern: ok\n',
  "evals/renamed-dir/prompt.md": "Say ok.\n",
};

test("with a case list, only the named cases are copied, matching case.yaml name else dir name, keeping non-case files and nesting", () => {
  withPlugin(SELECTION_SUITE, (dir) => {
    const run = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-deterministic", "--cases", "alias-name nested judged"],
      { encoding: "utf8" },
    );
    assert.equal(run.status, 0, run.stderr);
    const outJson = JSON.parse(run.stdout);
    assert.deepEqual(outJson, {
      evalDir: "evals",
      kept: ["group/nested", "renamed-dir"],
      dropped: ["judged"],
      stripped: {},
      selected: ["alias-name", "nested", "judged"],
    });
    const out = join(dir, "evals-deterministic");
    assert.ok(existsSync(join(out, "renamed-dir/case.yaml")));
    assert.ok(existsSync(join(out, "group/nested/graders/used.md")));
    assert.ok(existsSync(join(out, "README.md")));
    assert.ok(existsSync(join(out, "fixtures/sample.txt")));
    assert.ok(existsSync(join(out, "mocks/server.json")));
    assert.ok(existsSync(join(out, "group/helper.txt")));
    assert.ok(!existsSync(join(out, "regex-only")));
    assert.ok(!existsSync(join(out, "group/other")));
    assert.ok(!existsSync(join(out, "judged")));
    assert.ok(!existsSync(join(out, "listed")));
    assert.ok(!existsSync(join(out, "results")));
  });
});

test("a left-out case whose scaffold a kept case calls is staged without its case files, transitively", () => {
  const chained = {
    ...SELECTION_SUITE,
    "evals/fork/prompt.md": "Reassess.\n",
    "evals/fork/graders/g.md": "---\ntype: regex\npattern: ok\n---\n",
    "evals/fork/scaffold.sh":
      'bash "$(dirname "${BASH_SOURCE[0]}")/../continue/scaffold.sh" --fork\n',
    "evals/continue/prompt.md": "Continue.\n",
    "evals/continue/case.yaml": 'schema_version: "1"\nname: continue\n',
    "evals/continue/covers.txt": "## Steps\n",
    "evals/continue/graders/g.md": "---\ntype: regex\npattern: ok\n---\n",
    "evals/continue/samples/g.json": "{}\n",
    "evals/continue/scaffold.sh":
      'bash "$(dirname "$0")/../base/setup.sh"\nbash "$(dirname "$0")/../fixtures/sample.sh"\n',
    "evals/continue/data.txt": "seed\n",
    "evals/base/prompt.md": "Base.\n",
    "evals/base/graders/g.md": "---\ntype: regex\npattern: ok\n---\n",
    "evals/base/setup.sh": "true\n",
  };
  withPlugin(chained, (dir) => {
    const run = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-selected", "--cases", "fork alias-name", "--keep-judged"],
      {
        encoding: "utf8",
      },
    );
    assert.equal(run.status, 0, run.stderr);
    const result = JSON.parse(run.stdout);
    assert.deepEqual(result.kept, ["fork", "renamed-dir"]);
    assert.deepEqual(result.support, ["base", "continue"]);
    const out = join(dir, "evals-selected");
    assert.ok(existsSync(join(out, "continue/scaffold.sh")));
    assert.ok(existsSync(join(out, "continue/data.txt")));
    assert.ok(existsSync(join(out, "base/setup.sh")));
    for (const file of ["prompt.md", "case.yaml", "covers.txt", "graders", "samples"]) {
      assert.ok(!existsSync(join(out, "continue", file)), file);
    }
    assert.ok(!existsSync(join(out, "base/prompt.md")));
    assert.ok(!existsSync(join(out, "regex-only")));
  });
});

test("a ../ path is resolved from the calling case, through groups and nesting, and a cycle ends", () => {
  const regex = "---\ntype: regex\npattern: ok\n---\n";
  const paths = {
    "evals/g/a/prompt.md": "A.\n",
    "evals/g/a/graders/g.md": regex,
    "evals/g/a/scaffold.sh":
      'bash "$here/../../b/scaffold.sh"\nbash "$here/../../group/sub/setup.sh"\n',
    "evals/g/b/prompt.md": "Not this b.\n",
    "evals/g/b/graders/g.md": regex,
    "evals/b/prompt.md": "B.\n",
    "evals/b/graders/g.md": regex,
    "evals/b/scaffold.sh": 'bash "$here/../c/scaffold.sh"\n',
    "evals/c/prompt.md": "C.\n",
    "evals/c/graders/g.md": regex,
    "evals/c/scaffold.sh": 'bash "$here/../b/scaffold.sh"\n',
    "evals/group/sub/prompt.md": "Sub.\n",
    "evals/group/sub/graders/g.md": regex,
    "evals/group/sub/setup.sh": "true\n",
  };
  withPlugin(paths, (dir) => {
    const result = deterministicSuite(dir, "evals-selected", { cases: "a", keepJudged: true });
    assert.deepEqual(result.support, ["b", "c", "group/sub"]);
    assert.ok(existsSync(join(dir, "evals-selected/group/sub/setup.sh")));
    assert.ok(!existsSync(join(dir, "evals-selected/g/b")));
  });
});

test("a support dir holding a nested case stops the staging instead of adding the case", () => {
  const regex = "---\ntype: regex\npattern: ok\n---\n";
  const paths = {
    "evals/a/prompt.md": "A.\n",
    "evals/a/graders/g.md": regex,
    "evals/a/scaffold.sh": 'bash "$here/../p/scaffold.sh"\n',
    "evals/p/prompt.md": "P.\n",
    "evals/p/graders/g.md": regex,
    "evals/p/scaffold.sh": "true\n",
    "evals/p/sub/prompt.md": "Hidden.\n",
    "evals/p/sub/graders/judge.md": "---\ntype: llm\n---\nJudge it.\n",
  };
  withPlugin(paths, (dir) => {
    assert.throws(
      () => deterministicSuite(dir, "evals-selected", { cases: "a", keepJudged: true }),
      /are not the kept ones/,
    );
    assert.ok(!existsSync(join(dir, "evals-selected")));
  });
});

test("a case list whose kept cases call no left-out case writes no support field", () => {
  withPlugin(SELECTION_SUITE, (dir) => {
    const result = deterministicSuite(dir, "evals-selected", {
      cases: "alias-name",
      keepJudged: true,
    });
    assert.equal(result.support, undefined);
  });
});

test("a case.yaml opening with a --- document marker still yields its name for a case list", () => {
  const marked = {
    ...SELECTION_SUITE,
    "evals/marked-dir/case.yaml":
      '---\nschema_version: "1"\nname: marked-name\ngraders:\n  - name: says-ok\n    type: regex\n    pattern: ok\n',
    "evals/marked-dir/prompt.md": "Say ok.\n",
  };
  withPlugin(marked, (dir) => {
    const run = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-deterministic", "--cases", "marked-name alias-name"],
      {
        encoding: "utf8",
      },
    );
    assert.equal(run.status, 0, run.stderr);
    assert.deepEqual(JSON.parse(run.stdout).selected, ["marked-name", "alias-name"]);
    assert.ok(existsSync(join(dir, "evals-deterministic/marked-dir/case.yaml")));
  });
});

test("a listed case name that matches no case or violates NAME exits 2 and writes nothing", () => {
  withPlugin(SELECTION_SUITE, (dir) => {
    const missing = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-deterministic", "--cases", "alias-name no-such-case"],
      { encoding: "utf8" },
    );
    assert.equal(missing.status, 2);
    assert.match(missing.stderr, /no-such-case/);
    assert.ok(!existsSync(join(dir, "evals-deterministic")));

    const badName = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-deterministic", "--cases", "-bad"],
      { encoding: "utf8" },
    );
    assert.equal(badName.status, 2);
    assert.ok(!existsSync(join(dir, "evals-deterministic")));

    const noArg = spawnSync(process.execPath, [SCRIPT, dir, "evals-deterministic", "--cases"], {
      encoding: "utf8",
    });
    assert.equal(noArg.status, 2);
    assert.ok(!existsSync(join(dir, "evals-deterministic")));
  });
});

test("an empty or absent case list leaves the output byte-for-byte identical to today", () => {
  withPlugin({ ...SELECTION_SUITE, ...MIXED }, (dir) => {
    const without = spawnSync(process.execPath, [SCRIPT, dir, "out-without"], { encoding: "utf8" });
    const withEmpty = spawnSync(process.execPath, [SCRIPT, dir, "out-empty", "--cases", ""], {
      encoding: "utf8",
    });
    const withSpaces = spawnSync(process.execPath, [SCRIPT, dir, "out-spaces", "--cases", "   "], {
      encoding: "utf8",
    });
    assert.equal(without.status, 0, without.stderr);
    assert.equal(withEmpty.status, 0, withEmpty.stderr);
    assert.equal(withSpaces.status, 0, withSpaces.stderr);
    assert.equal(withEmpty.stdout, without.stdout);
    assert.equal(withSpaces.stdout, without.stdout);
    assert.equal("selected" in JSON.parse(without.stdout), false);
    assert.deepEqual(snapshotTree(join(dir, "out-empty")), snapshotTree(join(dir, "out-without")));
    assert.deepEqual(snapshotTree(join(dir, "out-spaces")), snapshotTree(join(dir, "out-without")));
  });
});

test("keep-judged mode copies the named cases with llm and baseline graders intact", () => {
  withPlugin({ ...SELECTION_SUITE, ...MIXED }, (dir) => {
    const run = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-selected", "--cases", "judged listed mixed nested", "--keep-judged"],
      { encoding: "utf8" },
    );
    assert.equal(run.status, 0, run.stderr);
    assert.deepEqual(JSON.parse(run.stdout), {
      evalDir: "evals",
      kept: ["group/nested", "judged", "listed", "mixed"],
      dropped: [],
      stripped: {},
      selected: ["judged", "listed", "mixed", "nested"],
    });
    const out = join(dir, "evals-selected");
    assert.equal(
      readFileSync(join(out, "judged/graders/clear.md"), "utf8"),
      SUITE["evals/judged/graders/clear.md"],
    );
    assert.equal(
      readFileSync(join(out, "listed/case.yaml"), "utf8"),
      SUITE["evals/listed/case.yaml"],
    );
    assert.equal(
      readFileSync(join(out, "mixed/case.yaml"), "utf8"),
      MIXED["evals/mixed/case.yaml"],
    );
    assert.ok(existsSync(join(out, "mixed/samples/kind.json")));
    assert.ok(existsSync(join(out, "group/nested/graders/used.md")));
    assert.ok(existsSync(join(out, "mocks/server.json")));
    assert.ok(!existsSync(join(out, "regex-only")));
    assert.ok(!existsSync(join(out, "renamed-dir")));
    assert.ok(!existsSync(join(out, "results")));
  });
});

const TOOL_SUITE = {
  "evals/needs-bash/case.yaml": [
    'schema_version: "1.1"',
    "name: needs-bash",
    "graders:",
    "  - name: runs-guidance-read",
    "    type: tool_used",
    "    tool: Bash",
    "    input_match: 'org-standards\\.sh\\s+guidance\\b'",
    "    arm: both",
    "",
  ].join("\n"),
  "evals/needs-write/prompt.md": "Write the file.\n",
  "evals/needs-write/graders/wrote.md": "---\ntype: tool_used\ntool: Write\n---\n",
  "evals/needs-write/graders/says-done.md": "---\ntype: regex\npattern: done\n---\n",
  "evals/forbids-bash/case.yaml":
    'schema_version: "1.1"\nname: forbids-bash\ngraders:\n  - name: no-bash\n    type: tool_used\n    tool: Bash\n    min: 0\n    max: 0\n',
  "evals/uses-skill/prompt.md": "Use the skill.\n",
  "evals/uses-skill/graders/used.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  "evals/uses-mock/prompt.md": "Look it up.\n",
  "evals/uses-mock/graders/looked.md": "---\ntype: tool_used\ntool: mcp__plugin_p_db__query\n---\n",
};

test("read-only mode drops each case a tool_used grader fails without a tool outside the read-only set, and names the tool", () => {
  withPlugin(TOOL_SUITE, (dir) => {
    const lines = [];
    const result = deterministicSuite(dir, "evals-deterministic", {
      readOnly: true,
      warn: (line) => lines.push(line),
    });
    assert.deepEqual(
      result.kept,
      ["forbids-bash", "uses-mock", "uses-skill"],
      "a min: 0 max: 0 grader, a read-only tool and an MCP tool stay",
    );
    assert.deepEqual(result.dropped, ["needs-bash", "needs-write"]);
    assert.deepEqual(result.ungranted, { "needs-bash": ["Bash"], "needs-write": ["Write"] });
    assert.equal(lines.length, 2);
    assert.match(
      lines[0],
      /^deterministic-suite: needs-bash dropped: a tool_used grader needs Bash, /,
    );
    assert.match(
      lines[1],
      /^deterministic-suite: needs-write dropped: a tool_used grader needs Write, /,
    );
    assert.ok(!existsSync(join(dir, "evals-deterministic/needs-bash")));
    assert.ok(existsSync(join(dir, "evals-deterministic/uses-skill/graders/used.md")));
  });
});

test("read-only mode drops a case whose named skill has a pre-computed line, and keeps one whose skill has none", () => {
  const suite = {
    "skills/marked/SKILL.md":
      "---\nallowed-tools: Bash(date -u)\n---\n\nInvocation marker: !`date -u`\n",
    "skills/plain/SKILL.md":
      "---\n---\n\nShow `!literal` text and a marker after a backtick: `x`!`date`.\n",
    "evals/by-slash/prompt.md":
      "---\nallowed_tools: [Read, Skill, Bash]\n---\n\n/p:marked check my work.\n",
    "evals/by-slash/graders/fired.md": "---\ntype: tool_used\ntool: Skill\n---\n",
    "evals/by-tag/case.yaml":
      'schema_version: "1.1"\nname: by-tag\ntags: [marked]\nexecution:\n  prompt: "Check my work."\ngraders:\n  - name: says-ok\n    type: regex\n    pattern: ok\n',
    "evals/plain-skill/prompt.md": "/p:plain check my work.\n",
    "evals/plain-skill/graders/fired.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  };
  withPlugin(suite, (dir) => {
    const lines = [];
    const result = deterministicSuite(dir, "evals-deterministic", {
      readOnly: true,
      warn: (line) => lines.push(line),
    });
    assert.deepEqual(result.kept, ["plain-skill"]);
    assert.deepEqual(result.ungranted, { "by-slash": ["Bash"], "by-tag": ["Bash"] });
    assert.match(
      lines[0],
      /^deterministic-suite: by-slash dropped: skills\/marked\/SKILL\.md has a pre-computed line, which loads only with Bash, /,
    );
    assert.equal(lines.length, 2);
  });
});

test("read-only mode names both drop reasons and keeps a case whose tag names no skill", () => {
  const suite = {
    "skills/marked/SKILL.md": "---\n---\n\nInvocation marker: !`date -u`\n",
    "evals/both-causes/prompt.md": "/p:marked write it.\n",
    "evals/both-causes/graders/wrote.md": "---\ntype: tool_used\ntool: Write\n---\n",
    "evals/no-such-skill/prompt.md": "---\ntags: [absent]\n---\n\nCheck my work.\n",
    "evals/no-such-skill/graders/fired.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  };
  withPlugin(suite, (dir) => {
    const lines = [];
    const result = deterministicSuite(dir, "evals-deterministic", {
      readOnly: true,
      warn: (line) => lines.push(line),
    });
    assert.deepEqual(result.kept, ["no-such-skill"]);
    assert.deepEqual(result.ungranted, { "both-causes": ["Bash", "Write"] });
    assert.deepEqual(lines.length, 1);
    assert.match(
      lines[0],
      /^deterministic-suite: both-causes dropped: skills\/marked\/SKILL\.md has a pre-computed line, which loads only with Bash, and a tool_used grader needs Write, /,
    );
  });
});

test("read-only mode drops a case whose allowed_tools names a tool outside READ_ONLY_TOOLS, even with a max: 0 grader", () => {
  const suite = {
    "evals/declares-bash/case.yaml": [
      'schema_version: "1.1"',
      "name: declares-bash",
      "graders:",
      "  - name: no-bash",
      "    type: tool_used",
      "    tool: Bash",
      "    min: 0",
      "    max: 0",
      "",
    ].join("\n"),
    "evals/declares-bash/prompt.md":
      "---\nallowed_tools: [Skill, Bash, Read, Glob, Grep]\n---\n\nCheck this.\n",
    "evals/exec-write/case.yaml": [
      'schema_version: "1.1"',
      "name: exec-write",
      "execution:",
      '  allowed_tools: [Read, "Bash(git:*)", Write]',
      "graders:",
      "  - name: says-ok",
      "    type: regex",
      "    pattern: ok",
      "",
    ].join("\n"),
    "evals/exec-write/prompt.md": "Check this.\n",
    "evals/prompt-overrides/case.yaml": [
      'schema_version: "1.1"',
      "name: prompt-overrides",
      "execution:",
      "  allowed_tools: [Read, Bash]",
      "graders:",
      "  - name: says-ok",
      "    type: regex",
      "    pattern: ok",
      "",
    ].join("\n"),
    "evals/prompt-overrides/prompt.md":
      '---\nallowed_tools: [Read, Skill, "Read(a.md)", mcp__plugin_p_db__query]\n---\n\nCheck this.\n',
    "evals/graded-and-declared/case.yaml": [
      'schema_version: "1.1"',
      "name: graded-and-declared",
      "graders:",
      "  - name: wrote",
      "    type: tool_used",
      "    tool: Write",
      "",
    ].join("\n"),
    "evals/graded-and-declared/prompt.md":
      "---\nallowed_tools: [Read, Bash, Write, Edit]\n---\n\nDo both.\n",
  };
  withPlugin(suite, (dir) => {
    const lines = [];
    const result = deterministicSuite(dir, "evals-deterministic", {
      readOnly: true,
      warn: (line) => lines.push(line),
    });
    assert.deepEqual(result.kept, ["prompt-overrides"]);
    assert.deepEqual(result.dropped, ["declares-bash", "exec-write", "graded-and-declared"]);
    assert.deepEqual(result.ungranted, {
      "declares-bash": ["Bash"],
      "exec-write": ["Bash", "Write"],
      "graded-and-declared": ["Bash", "Edit", "Write"],
    });
    assert.equal(lines.length, 3);
    assert.match(
      lines[0],
      /^deterministic-suite: declares-bash dropped: allowed_tools declares Bash, /,
    );
    assert.match(
      lines[1],
      /^deterministic-suite: exec-write dropped: allowed_tools declares Bash, Write, /,
    );
    assert.match(
      lines[2],
      /^deterministic-suite: graded-and-declared dropped: a tool_used grader needs Write, and allowed_tools declares Bash, Edit, /,
    );
    assert.ok(!existsSync(join(dir, "evals-deterministic/declares-bash")));
    assert.ok(existsSync(join(dir, "evals-deterministic/prompt-overrides/case.yaml")));
  });
});

test("without read-only mode the same cases are all kept and no ungranted field is written", () => {
  withPlugin(TOOL_SUITE, (dir) => {
    const result = deterministicSuite(dir, "evals-deterministic");
    assert.deepEqual(result.kept, [
      "forbids-bash",
      "needs-bash",
      "needs-write",
      "uses-mock",
      "uses-skill",
    ]);
    assert.ok(!("ungranted" in result));
  });
});

test("--read-only with a case list drops a named case that needs an ungranted tool without calling it unknown", () => {
  withPlugin(TOOL_SUITE, (dir) => {
    const run = spawnSync(
      process.execPath,
      [SCRIPT, dir, "evals-deterministic", "--cases", "needs-bash uses-skill", "--read-only"],
      { encoding: "utf8" },
    );
    assert.equal(run.status, 0, run.stderr);
    assert.deepEqual(JSON.parse(run.stdout), {
      evalDir: "evals",
      kept: ["uses-skill"],
      dropped: ["needs-bash"],
      stripped: {},
      ungranted: { "needs-bash": ["Bash"] },
      selected: ["needs-bash", "uses-skill"],
    });
    assert.match(run.stderr, /needs-bash dropped: a tool_used grader needs Bash/);
  });
});

test("--from stages the named directory instead of the manifest's eval dir, and takes only a plain name", () => {
  const probe = {
    "probe-evals/p1/prompt.md": "Say hi.\n",
    "probe-evals/p1/graders/skill-fired.md": "---\ntype: tool_used\ntool: Skill\n---\n",
  };
  withPlugin({ ...SUITE, ...probe }, (dir) => {
    const cli = (...args) =>
      spawnSync(process.execPath, [SCRIPT, dir, "evals-selected", ...args], { encoding: "utf8" });
    const out = cli("--from", "probe-evals", "--read-only");
    assert.equal(out.status, 0, out.stderr);
    const result = JSON.parse(out.stdout);
    assert.equal(result.evalDir, "probe-evals");
    assert.deepEqual(result.kept, ["p1"]);
    assert.deepEqual(readdirSync(join(dir, "evals-selected")), ["p1"]);
    assert.match(
      cli("--from", "probe-evals", "--cases", "regex-only").stderr,
      /unknown case: regex-only/,
    );
    for (const bad of [
      ["--from", "../x"],
      ["--from", ".x"],
      ["--from", "a/b"],
      ["--from"],
      ["--from", "probe-evals", "--from", "evals"],
      ["--from", "evals-selected"],
      ["--from", "absent"],
    ]) {
      assert.equal(cli(...bad).status, 2, bad.join(" "));
    }
  });
});
