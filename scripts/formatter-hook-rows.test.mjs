// test-scope: plugins/bash-format/hooks/hooks.json plugins/go-format/hooks/hooks.json plugins/javascript-format/hooks/hooks.json
// test-scope: plugins/markdown-format/hooks/hooks.json plugins/python-format/hooks/hooks.json plugins/eol-normalizer/hooks/hooks.json
// test-scope: plugins/bash-format/hooks/bash-format.sh plugins/go-format/hooks/go-format.sh plugins/javascript-format/hooks/javascript-format.sh
// test-scope: plugins/markdown-format/hooks/markdown-format.sh plugins/python-format/hooks/python-format.sh

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const repo = join(dirname(fileURLToPath(import.meta.url)), "..");
const rows = (plugin) =>
  JSON.parse(readFileSync(join(repo, "plugins", plugin, "hooks", "hooks.json"), "utf8")).hooks;

function jqPathFilter(plugin) {
  const script = readFileSync(join(repo, "plugins", plugin, "hooks", `${plugin}.sh`), "utf8");
  const m = /\| select\(test\("((?:[^"\\]|\\.)*)"\)\)' <<<"\$INPUT"/.exec(script);
  return m ? new RegExp(JSON.parse(`"${m[1]}"`)) : null;
}
const fileSet = (plugin) => (plugin === "eol-normalizer" ? /^/ : jqPathFilter(plugin));

function filterExtensions(re) {
  const body = re.source.replace(/^\\\./, "").replace(/\$$/, "");
  const alts = body.startsWith("(") && body.endsWith(")") ? body.slice(1, -1).split("|") : [body];
  return new Set(
    alts.flatMap((alt) => {
      const optional = /^(\w*)(\w)\?$/.exec(alt);
      if (optional) return [`.${optional[1]}`, `.${optional[1]}${optional[2]}`];
      assert.match(alt, /^\w+$/, `unexpanded path filter alternative ${alt} in ${re.source}`);
      return [`.${alt}`];
    }),
  );
}

const PLUGINS = [
  "bash-format",
  "go-format",
  "javascript-format",
  "markdown-format",
  "python-format",
  "eol-normalizer",
];
const PER_TYPE = PLUGINS.filter((p) => p !== "eol-normalizer");
const WRITE_TOOLS = new Set(["Write", "Edit", "MultiEdit"]);
const IF_SHAPE = /^(Edit|Write)\(\/\/\*\*\/\*(\.[A-Za-z0-9]+)\)$/;

const ifExtensions = (plugin, tool) =>
  new Set(
    rows(plugin)
      .PostToolUse.flatMap((g) => g.hooks)
      .map((h) => IF_SHAPE.exec(h.if ?? ""))
      .filter((m) => m && m[1] === tool)
      .map((m) => m[2]),
  );

function startsFor(plugin, call) {
  let n = 0;
  for (const group of rows(plugin).PostToolUse ?? []) {
    if (!group.matcher.split("|").includes(call.tool_name)) continue;
    for (const handler of group.hooks) {
      if (handler.if === undefined) {
        n++;
        continue;
      }
      const m = IF_SHAPE.exec(handler.if);
      assert.ok(m, `${plugin}: if ${handler.if} is not the modeled <Tool>(//**/*.<ext>) shape`);
      const path = call.tool_input?.file_path ?? "";
      if (m[1] === call.tool_name && path.replaceAll("\\", "/").split("/").pop().endsWith(m[2]))
        n++;
    }
  }
  return n;
}

const CALLS = [
  { tool_name: "Read", tool_input: { file_path: "/repo/a.py" } },
  { tool_name: "Read", tool_input: { file_path: "/repo/README.md" } },
  { tool_name: "Grep", tool_input: { pattern: "x", path: "/repo/b.ts" } },
  { tool_name: "Glob", tool_input: { pattern: "**/*.go" } },
  { tool_name: "Bash", tool_input: { command: "shfmt -w run.sh" } },
  { tool_name: "NotebookEdit", tool_input: { notebook_path: "/repo/n.ipynb" } },
  ...[
    "a.py",
    "a.pyi",
    "run.sh",
    "x.bash",
    "main.go",
    "README.md",
    "r.mdc",
    "notes.txt",
    "Makefile",
    "x.json",
    "x.jsonc",
    "x.ts",
    "x.tsx",
    "x.js",
    "x.jsx",
    "x.mjs",
    "x.cjs",
    "x.mts",
    "x.cts",
    "x.pyc",
    "x.md.bak",
    "x.gopher",
    ".eslintrc.json",
    ".github/x.md",
    ".claude/skills/s/a.py",
    ".changes/p/f.md",
  ].flatMap((f) =>
    ["Write", "Edit"].flatMap((t) => [
      { tool_name: t, tool_input: { file_path: `/repo/sub/${f}` } },
      { tool_name: t, tool_input: { file_path: `C:\\repo\\${f.replaceAll("/", "\\")}` } },
    ]),
  ),
];

test("each per-type script exposes the jq path filter its file set is read from", () => {
  for (const plugin of PER_TYPE)
    assert.ok(jqPathFilter(plugin), `${plugin}: no jq path filter found`);
});

for (const plugin of PER_TYPE) {
  test(`${plugin}: the Edit and Write if fields name exactly the extensions of the script's jq path filter`, () => {
    const want = filterExtensions(jqPathFilter(plugin));
    assert.deepEqual(ifExtensions(plugin, "Edit"), want);
    assert.deepEqual(ifExtensions(plugin, "Write"), want);
  });
}

for (const plugin of PLUGINS) {
  test(`${plugin}: no PostToolBatch row remains`, () => {
    assert.equal(rows(plugin).PostToolBatch, undefined);
  });

  test(`${plugin}: modeled on plugins/guardrails/README.md's if probe, a Write or Edit of a file in its set starts one process and every other call none`, () => {
    for (const call of CALLS) {
      const path = call.tool_input.file_path;
      const want =
        WRITE_TOOLS.has(call.tool_name) && typeof path === "string" && fileSet(plugin).test(path)
          ? 1
          : 0;
      assert.equal(
        startsFor(plugin, call),
        want,
        `${call.tool_name} ${path ?? JSON.stringify(call.tool_input)}`,
      );
    }
  });
}

test("eol-normalizer keeps MultiEdit, which the file-tool if patterns cannot name", () => {
  assert.equal(
    startsFor("eol-normalizer", {
      tool_name: "MultiEdit",
      tool_input: { file_path: "/repo/a.txt" },
    }),
    1,
  );
});
