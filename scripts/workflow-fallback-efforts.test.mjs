import assert from "node:assert/strict";
import { globSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const read = (path) => readFileSync(join(root, path), "utf8");
const DEFAULTS = "plugins/multi-agent/reference/defaults.yaml";
const WITH_ROLES = [
  "plugins/discovery/workflows/research-sweep.js",
  "plugins/knowledge/workflows/docpage-digest-batch.js",
  "plugins/multi-agent/workflows/drift-audit.js",
  "plugins/multi-agent/workflows/registry-audit.js",
  "plugins/planning/workflows/plan-panel.js",
  "plugins/testing/workflows/fix-until-green.js",
];

const roles = read(DEFAULTS).match(/^roles:\n((?: .*\n|\n)*)/m)[1];
const defaults = Object.fromEntries(
  [...roles.matchAll(/^ {2}(\w+):\n(?: {4}.*\n)*? {4}effort: (\w+)$/gm)].map(([, role, effort]) => [
    role,
    effort,
  ]),
);

const fallbacks = (source) => {
  const block = source.match(/^const FALLBACK_ROLES = \{\n([\s\S]*?)^\}/m)[1];
  return block
    .split("\n")
    .filter((line) => /^ {2}\w+:/.test(line))
    .map((line) => [
      line.match(/^ {2}(\w+):/)[1],
      [...line.matchAll(/effort: '(\w+)'/g)].map((m) => m[1]),
    ]);
};

test("the list names every workflow with fallback roles", () => {
  const found = globSync("plugins/*/workflows/*.js", { cwd: root })
    .map((path) => path.replaceAll("\\", "/"))
    .filter((path) => read(path).includes("FALLBACK_ROLES = {"));
  assert.deepEqual(found.sort(), WITH_ROLES);
});

for (const path of WITH_ROLES) {
  test(`${path} falls back to the efforts in defaults.yaml`, () => {
    const rows = fallbacks(read(path));
    assert.ok(rows.length > 0);
    for (const [role, efforts] of rows) {
      assert.ok(defaults[role], `${role} is a role in ${DEFAULTS}`);
      assert.ok(efforts.length > 0, role);
      for (const effort of efforts) assert.equal(effort, defaults[role], role);
    }
  });
}

test("fanout-sweep's model leaves fall back to the verifier effort", () => {
  const [, effort] = read("plugins/review/workflows/fanout-sweep.js").match(
    /^const FANOUT_MODEL_EFFORT = .*: '(\w+)'$/m,
  );
  assert.equal(effort, defaults.verifier);
});
