import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";

import { tempDir } from "#lib/test-tmp.mjs";

const SCRIPT = join(import.meta.dirname, "check-record-gates.mjs");
const RECORDS = "docs/conventions/ecosystems";
const GATE = [
  "gates:",
  "  - name: runner-policy",
  "    cmd: 'node \"${DIR:-$(printf ''%s'' \"$HOME\")}/policy.mjs\" --root .'",
  "    requires:",
  "      - name: ajv",
  '        probe: "test -d node_modules/ajv"',
  "",
].join("\n");
const OWN_RECORD = [
  'globs: [".github/workflows/*.yml"]',
  "build-cmd: null",
  "test-cmd: null",
  'check-cmd: "node policy.mjs --root ."',
  "",
].join("\n");

const run = (...args) => spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8" });

function check(records) {
  const root = tempDir("record-gates-");
  for (const [file, text] of Object.entries(records)) {
    mkdirSync(dirname(join(root, file)), { recursive: true });
    writeFileSync(join(root, file), text);
  }
  const { status, stdout, stderr } = run(root);
  return { status, stderr, findings: stdout.split("\n").filter(Boolean) };
}

test("refuses a gate in a yaml record and says how to fix it", () => {
  const { status, findings } = check({ [`${RECORDS}/yaml.yaml`]: GATE });
  assert.equal(status, 1);
  assert.equal(findings.length, 1);
  assert.ok(findings[0].startsWith(`${RECORDS}/yaml.yaml: gate runner-policy never runs.`), findings[0]);
  assert.match(findings[0], /Fix: write docs\/conventions\/ecosystems\/runner-policy\.yaml .*check-cmd/);
  assert.match(findings[0], /Not a fix: /);
});

test("accepts the gate once it is a record of its own", () => {
  const { status, findings } = check({
    [`${RECORDS}/yaml.yaml`]: 'fix-cmd: "yamlfmt <files>"\n',
    [`${RECORDS}/runner-policy.yaml`]: OWN_RECORD,
  });
  assert.deepEqual({ status, findings }, { status: 0, findings: [] });
});

test("reads every layer and folder that can hold a lint-only record", () => {
  const files = [
    `${RECORDS}/cross-cutting.yaml`,
    `${RECORDS}/yaml.local.yaml`,
    `${RECORDS}/yaml.org.yaml`,
    ".claude/ecosystems/yaml.yaml",
  ];
  const { status, findings } = check(Object.fromEntries(files.map((file) => [file, GATE])));
  assert.equal(status, 1);
  assert.deepEqual(findings.map((line) => line.split(":")[0]), files);
  assert.match(findings[2], /Fix: write docs\/conventions\/ecosystems\/runner-policy\.org\.yaml /);
});

test("names each gate of a list, whatever its YAML style", () => {
  const { findings } = check({
    [`${RECORDS}/yaml.yaml`]:
      "check-cmd: |\n  actionlint\n  yamllint .\ngates:\n- cmd: a\n  name: \"First gate\" # note\n- cmd: b\nnotes: >-\n  name: none\n",
    [`${RECORDS}/cross-cutting.yaml`]: "gates: [{name: flow, cmd: c}]\n",
  });
  assert.deepEqual(
    findings.map((line) => line.match(/: gate (.+?) never runs\. .*Fix: write (\S+) /).slice(1)),
    [
      ["#1", `${RECORDS}/<name>.yaml`],
      ["First gate", `${RECORDS}/<name>.yaml`],
      ["#2", `${RECORDS}/<name>.yaml`],
    ],
  );
});

test("accepts an empty list, no list, and gates that /toolchain:check runs", () => {
  const { status, findings } = check({
    [`${RECORDS}/yaml.yaml`]: "gates: [] # none\ncheck-cmd: |\n  gates:\n    - name: text\n",
    [`${RECORDS}/cross-cutting.yaml`]: "globs: ['**']\ngates: null\n",
    [`${RECORDS}/go.yaml`]: GATE,
  });
  assert.deepEqual({ status, findings }, { status: 0, findings: [] });
});

test("refuses a lint-only record that it cannot read", () => {
  const { status, findings } = check({ [`${RECORDS}/yaml.yaml`]: "gates: [\n" });
  assert.equal(status, 1);
  assert.match(findings[0], /^docs\/conventions\/ecosystems\/yaml\.yaml: .*Fix: .*Not a fix: /);
});

test("accepts a repository without records and refuses a missing folder", () => {
  assert.equal(check({}).status, 0);
  const { status, stderr } = run(join(tempDir("record-gates-"), "missing"));
  assert.equal(status, 2);
  assert.match(stderr, /usage: check-record-gates\.mjs <repo-root>/);
});
