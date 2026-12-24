// test-scope: docs/contracts/plugin-option-naming/shared-options.json
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { tempDir } from "../lib/test-tmp.mjs";
import { main } from "./sync-shared-plugin-options.mjs";

const SOURCE = "docs/contracts/plugin-option-naming/shared-options.json";

const ALPHA = `{
  "name": "alpha",
  "version": "1.0.0",
  "userConfig": {
    "output_dir": {
      "type": "directory",
      "title": "Output directory",
      "description": "Where alpha writes."
    },
    "branding": { "type": "string", "title": "Branding (JSON)", "description": "Shared help." }
  }
}
`;

const BETA = `{"name": "beta", "userConfig": {"branding": {"type": "string", "title": "Branding (JSON)", "description": "Shared help."},
  "output_dir": {"type": "directory", "title": "Output directory", "description": "Where beta writes."}}}
`;

const SHARED = {
  branding: { title: "Branding (JSON)", description: "Shared help." },
  output_dir: { title: "Output directory" },
};

const REGISTRY = "lib/view-registry.mjs";
const VIEW_REGISTRY = `export const OTHER = Object.freeze({ title: "Not this one" });

export const BRANDING_USER_CONFIG_OPTION = Object.freeze({
  key: "branding",
  type: "string",
  title: "Branding (JSON)",
  description:
    "Shared help.",
  default: "",
});
`;

function fixture({
  alpha = ALPHA,
  beta = BETA,
  shared = SHARED,
  registry = VIEW_REGISTRY,
  extra = {},
} = {}) {
  const root = tempDir("shared-options-");
  const files = {
    "plugins/alpha/.claude-plugin/plugin.json": alpha,
    "plugins/beta/.claude-plugin/plugin.json": beta,
    ...(registry === null ? {} : { [REGISTRY]: registry }),
    ...extra,
  };
  files[SOURCE] ??= `${JSON.stringify(shared, null, 2)}\n`;
  for (const [rel, text] of Object.entries(files)) {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  }
  return root;
}

function run(root, ...argv) {
  const lines = [];
  const code = main(argv, root, (line) => lines.push(line));
  return { code, lines };
}

const readBeta = (root) =>
  readFileSync(path.join(root, "plugins/beta/.claude-plugin/plugin.json"), "utf8");

test("--check passes when every copy matches the source", () => {
  assert.deepEqual(run(fixture(), "--check"), { code: 0, lines: [] });
});

test("--check fails, naming the copy, when one plugin's title is edited by hand", () => {
  const root = fixture({
    beta: BETA.replace('"title": "Branding (JSON)"', '"title": "Branding JSON"'),
  });
  assert.deepEqual(run(root, "--check"), {
    code: 1,
    lines: [
      `plugins/beta/.claude-plugin/plugin.json: userConfig "branding" title is "Branding JSON", want "Branding (JSON)" from ${SOURCE}`,
      "sync-shared-plugin-options: 1 copy stale; run node scripts/sync-shared-plugin-options.mjs",
    ],
  });
});

test("--check fails when one plugin's description of a shared option is edited by hand", () => {
  const root = fixture({ alpha: ALPHA.replace('"Shared help."', '"Alpha help."') });
  const { code, lines } = run(root, "--check");
  assert.equal(code, 1);
  assert.equal(
    lines[0],
    `plugins/alpha/.claude-plugin/plugin.json: userConfig "branding" description is "Alpha help.", want "Shared help." from ${SOURCE}`,
  );
});

test("a title-only entry leaves each plugin's own description alone", () => {
  const root = fixture({ beta: BETA.replace("Where beta writes.", "Somewhere else entirely.") });
  assert.deepEqual(run(root, "--check"), { code: 0, lines: [] });
});

test("the write mode restores the source text and changes no other byte", () => {
  const root = fixture({
    beta: BETA.replace('"title": "Output directory"', '"title": "Output folder"'),
  });
  const { code } = run(root);
  assert.equal(code, 0);
  assert.equal(readBeta(root), BETA);
  assert.deepEqual(run(root, "--check"), { code: 0, lines: [] });
});

test("a key two plugins declare with no source entry fails", () => {
  const { code, lines } = run(fixture({ shared: { branding: SHARED.branding } }), "--check");
  assert.equal(code, 1);
  assert.deepEqual(lines, [
    `${SOURCE}: userConfig "output_dir" is declared by 2 plugins (alpha, beta) but has no entry; add one`,
  ]);
});

test("a source entry fewer than two plugins declare fails", () => {
  const shared = { ...SHARED, gone_key: { title: "Gone" } };
  const { code, lines } = run(fixture({ shared }), "--check");
  assert.equal(code, 1);
  assert.deepEqual(lines, [
    `${SOURCE}: entry "gone_key" is declared by 0 plugins, not two or more; remove the entry`,
  ]);
});

const readRegistry = (root) => readFileSync(path.join(root, REGISTRY), "utf8");

test("--check fails when the branding constant's title differs from the source", () => {
  const root = fixture({
    registry: VIEW_REGISTRY.replace('title: "Branding (JSON)"', 'title: "Branding"'),
  });
  assert.deepEqual(run(root, "--check"), {
    code: 1,
    lines: [
      `${REGISTRY}: BRANDING_USER_CONFIG_OPTION title is "Branding", want "Branding (JSON)" from ${SOURCE}`,
      "sync-shared-plugin-options: 1 copy stale; run node scripts/sync-shared-plugin-options.mjs",
    ],
  });
});

test("--check fails when the branding constant's description differs from the source", () => {
  const { code, lines } = run(
    fixture({ registry: VIEW_REGISTRY.replace('"Shared help."', '"Own help."') }),
    "--check",
  );
  assert.equal(code, 1);
  assert.equal(
    lines[0],
    `${REGISTRY}: BRANDING_USER_CONFIG_OPTION description is "Own help.", want "Shared help." from ${SOURCE}`,
  );
});

test("the write mode restores the branding constant and changes no other byte", () => {
  const drifted = VIEW_REGISTRY.replace('title: "Branding (JSON)"', 'title: "Branding"').replace(
    '"Shared help."',
    '"Own help."',
  );
  const root = fixture({ registry: drifted });
  assert.equal(run(root).code, 0);
  assert.equal(readRegistry(root), VIEW_REGISTRY);
});

test("a branding entry with no branding constant to write fails", () => {
  const { code, lines } = run(fixture({ registry: null }), "--check");
  assert.equal(code, 1);
  assert.deepEqual(lines, [
    `${REGISTRY}: no BRANDING_USER_CONFIG_OPTION constant to hold the "branding" entry`,
  ]);
});

const twoPlugins = (key, title) => ({
  alpha: `{"name": "alpha", "userConfig": {"${key}": {"type": "string", "title": "${title}", "description": "A."}}}\n`,
  beta: `{"name": "beta", "userConfig": {"${key}": {"type": "string", "title": "${title}", "description": "B."}}}\n`,
});

test("a key named like an Object.prototype member with no entry still fails as missing", () => {
  const { code, lines } = run(
    fixture({ ...twoPlugins("constructor", "Builder"), shared: {}, registry: null }),
    "--check",
  );
  assert.equal(code, 1);
  assert.deepEqual(lines, [
    `${SOURCE}: userConfig "constructor" is declared by 2 plugins (alpha, beta) but has no entry; add one`,
  ]);
});

test("an entry named like an Object.prototype member is checked as a plain entry", () => {
  const root = fixture({
    ...twoPlugins("toString", "Text form"),
    shared: { toString: { title: "Text form" } },
    registry: null,
  });
  assert.deepEqual(run(root, "--check"), { code: 0, lines: [] });
});

test("a malformed entry reports one failure line", () => {
  for (const entry of [
    "Output directory",
    null,
    { title: 7 },
    { title: "Output directory", description: [] },
  ]) {
    const root = fixture({ shared: { ...SHARED, output_dir: entry } });
    assert.deepEqual(run(root, "--check"), {
      code: 1,
      lines: [
        `${SOURCE}: entry "output_dir" must be an object with a string title and an optional string description`,
      ],
    });
  }
});

test("a source that is not a JSON object reports one failure line", () => {
  for (const text of ["[1, 2]\n", "{not json\n"]) {
    const root = fixture({ extra: { [SOURCE]: text } });
    const { code, lines } = run(root, "--check");
    assert.equal(code, 1);
    assert.equal(lines.length, 1);
    assert.match(lines[0], new RegExp(`^${SOURCE}: must be a JSON object of entries`));
  }
});

test("a branding constant with no closing brace fails instead of hanging", () => {
  const root = fixture({
    registry:
      'export const BRANDING_USER_CONFIG_OPTION = Object.freeze({\n  title: "Branding (JSON)",\n  description: "Shared help\n',
  });
  for (const argv of [["--check"], []]) {
    const { code, lines } = run(root, ...argv);
    assert.equal(code, 1);
    assert.deepEqual(lines, [`${REGISTRY}: BRANDING_USER_CONFIG_OPTION is not closed`]);
  }
});

test("a missing source fails", () => {
  const root = fixture();
  rmSync(path.join(root, SOURCE));
  assert.deepEqual(run(root, "--check"), { code: 1, lines: [`${SOURCE}: missing`] });
});

test("a shared title over 28 characters fails, since the shared source is never baselined", () => {
  const long = "Twenty-nine characters long x";
  const root = fixture({
    alpha: ALPHA.replace('"Output directory"', `"${long}"`),
    beta: BETA.replace('"Output directory"', `"${long}"`),
    shared: { ...SHARED, output_dir: { title: long } },
  });
  assert.deepEqual(run(root, "--check"), {
    code: 1,
    lines: [
      `${SOURCE}: entry "output_dir" title "${long}" is 29 characters, over the 28-character limit; a shared title is never baselined`,
    ],
  });
  const fits = fixture({
    alpha: ALPHA.replace('"Output directory"', '"Twenty-eight characters long"'),
    beta: BETA.replace('"Output directory"', '"Twenty-eight characters long"'),
    shared: { ...SHARED, output_dir: { title: "Twenty-eight characters long" } },
  });
  assert.deepEqual(run(fits, "--check"), { code: 0, lines: [] });
});

test("a malformed plugin manifest reports one failure line naming the file", () => {
  const root = fixture({ beta: '{"name": "beta", "userConfig": {\n' });
  const { code, lines } = run(root, "--check");
  assert.equal(code, 1);
  assert.equal(lines.length, 1);
  assert.match(lines[0], /^plugins\/beta\/\.claude-plugin\/plugin\.json: not valid JSON \(/);
});

test("the write mode rewrites only the named key when another key would match it as a regular expression", () => {
  const decoy = `{"name": "beta", "userConfig": {"aXb": {"type": "string", "title": "Decoy", "description": "Keep."},
  "a.b": {"type": "string", "title": "Old", "description": "B."}}}
`;
  const alpha = `{"name": "alpha", "userConfig": {"a.b": {"type": "string", "title": "Dotted", "description": "A."}}}\n`;
  const root = fixture({
    alpha,
    beta: decoy,
    shared: { "a.b": { title: "Dotted" } },
    registry: null,
  });
  assert.equal(run(root).code, 0);
  assert.equal(readBeta(root), decoy.replace('"title": "Old"', '"title": "Dotted"'));
});
