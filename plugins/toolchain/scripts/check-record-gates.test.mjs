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

const suggestedRecord = (finding) => finding.match(/ write (\S+) /)[1];

test("refuses a gate in a yaml record and says how to fix it", () => {
  const { status, findings } = check({ [`${RECORDS}/yaml.yaml`]: GATE });
  assert.equal(status, 1);
  assert.equal(findings.length, 1);
  assert.ok(
    findings[0].startsWith(`${RECORDS}/yaml.yaml: gate runner-policy never runs.`),
    findings[0],
  );
  assert.match(
    findings[0],
    /Fix: .* write docs\/conventions\/ecosystems\/runner-policy\.yaml .*check-cmd/,
  );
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
  assert.deepEqual(
    findings.map((line) => line.split(":")[0]),
    files,
  );
  assert.deepEqual(
    findings.map(suggestedRecord),
    ["", ".local", ".org", ""].map((layer) => `${RECORDS}/runner-policy${layer}.yaml`),
  );
});

test("names each gate of a list, whatever its YAML style", () => {
  const { findings } = check({
    [`${RECORDS}/yaml.yaml`]:
      'check-cmd: |\n  actionlint\n  yamllint .\ngates:\n- cmd: a\n  name: "First gate" # note\n- cmd: b\n- name: "Check #1" # note\n- name: Third\n    gate\nnotes: >-\n  name: none\n',
    [`${RECORDS}/cross-cutting.yaml`]: "gates: [{name: flow, cmd: c}]\n",
  });
  assert.deepEqual(
    findings.map((line) => [line.match(/: gate (.+?) never runs\./)[1], suggestedRecord(line)]),
    [
      ["#1", `${RECORDS}/<name>.yaml`],
      ["First gate", `${RECORDS}/<name>.yaml`],
      ["#2", `${RECORDS}/<name>.yaml`],
      ["Check #1", `${RECORDS}/<name>.yaml`],
      ["Third gate", `${RECORDS}/<name>.yaml`],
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

test("tells an empty flow collection from a filled one when it spans lines", () => {
  const verdict = (gates) => {
    const { status, findings } = check({ [`${RECORDS}/yaml.yaml`]: `${gates}\ncheck-cmd: a\n` });
    return { status, count: findings.length };
  };
  for (const gates of ["gates: [\n]", "gates: [ # none\n  # yet ]\n\n  ] # end", "gates: {\n}"]) {
    assert.deepEqual(verdict(gates), { status: 0, count: 0 }, gates);
  }
  for (const gates of [
    "gates: [\n  {name: a, cmd: b}\n]",
    "gates: [ # one\n  {name: a, cmd: b}]",
    "gates: [\n  []\n]",
  ]) {
    assert.deepEqual(verdict(gates), { status: 1, count: 1 }, gates);
  }
});

test("suggests a name that no record has when the gate's name is taken", () => {
  const gateNamed = (name) => `gates:\n  - name: ${name}\n    cmd: a\n`;
  const { findings } = check({
    [`${RECORDS}/cross-cutting.yaml`]: gateNamed("yaml"),
    [`${RECORDS}/yaml.local.yaml`]: gateNamed("bash"),
    [`${RECORDS}/bash.yaml`]: OWN_RECORD,
  });
  assert.deepEqual(findings.map(suggestedRecord), [
    `${RECORDS}/<name>.yaml`,
    `${RECORDS}/<name>.local.yaml`,
  ]);
});

test("refuses gates written as a mapping instead of a list", () => {
  for (const gates of [
    "gates:\n  runner-policy:\n    cmd: b\n",
    "gates: {runner-policy: {cmd: b}}\n",
  ]) {
    const { status, findings } = check({ [`${RECORDS}/yaml.yaml`]: gates });
    assert.deepEqual({ status, count: findings.length }, { status: 1, count: 1 }, gates);
  }
});

test("accepts a record with no key left once its only gates have moved", () => {
  for (const text of ["", "# Ecosystem Commands contract\n", "---\n# header\n"]) {
    const { status, findings } = check({
      [`${RECORDS}/yaml.yaml`]: text,
      [`${RECORDS}/runner-policy.yaml`]: OWN_RECORD,
    });
    assert.deepEqual({ status, findings }, { status: 0, findings: [] }, JSON.stringify(text));
  }
});

test("refuses a lint-only record that it cannot read, valid YAML or not", () => {
  const unreadable = [
    "gates: [\n",
    "{gates: [{name: a, cmd: b}]}\n",
    "x: &g\n  - name: a\ngates: *g\n",
    "? gates\n: []\n",
  ];
  for (const text of unreadable) {
    const { status, findings } = check({ [`${RECORDS}/yaml.yaml`]: text });
    assert.equal(status, 1, text);
    assert.match(
      findings[0],
      /^docs\/conventions\/ecosystems\/yaml\.yaml: cannot be read .*Fix: .*block style.*Not a fix: /,
    );
  }
});

test("accepts a repository without records and refuses a missing folder", () => {
  assert.equal(check({}).status, 0);
  const { status, stderr } = run(join(tempDir("record-gates-"), "missing"));
  assert.equal(status, 2);
  assert.match(stderr, /usage: check-record-gates\.mjs <repo-root>/);
});

test("flags gates declared under automation.json#conventions.ecosystems and respects existing ids there", () => {
  const { status, findings } = check({
    "automation.json": JSON.stringify({
      conventions: {
        ecosystems: {
          yaml: {
            gates: [
              { name: "actionlint", cmd: "actionlint" },
              { name: "bash", cmd: "shellcheck" },
            ],
          },
          bash: { "check-cmd": "shellcheck" },
        },
      },
    }),
  });
  assert.equal(status, 1);
  assert.equal(findings.length, 2);
  assert.match(
    findings[0],
    /^automation\.json#conventions\.ecosystems\.yaml: gate actionlint never runs\./,
  );
  assert.deepEqual(
    findings.map((finding) => finding.match(/ add (\S+) in automation\.json/)[1]),
    ["conventions.ecosystems.actionlint", "conventions.ecosystems.<name>"],
  );
  for (const finding of findings) {
    assert.match(finding, /delete only that ecosystem's entry when no key is left/);
    assert.doesNotMatch(finding, /docs\/conventions\/ecosystems|delete this file/);
  }
});
