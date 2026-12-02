import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { readLayers, resolve } from "../lib/config-cascade.mjs";

const SCHEMA_PATH = fileURLToPath(new URL("../schemas/improvement.schema.json", import.meta.url));
const MANIFEST_PATH = fileURLToPath(new URL("../.claude-plugin/plugin.json", import.meta.url));
const SETUP_SKILL_PATH = fileURLToPath(new URL("../skills/setup/SKILL.md", import.meta.url));

const schema = JSON.parse(readFileSync(SCHEMA_PATH, "utf8"));
const manifest = JSON.parse(readFileSync(MANIFEST_PATH, "utf8"));
const setupSkill = readFileSync(SETUP_SKILL_PATH, "utf8");

const DEFAULTS = Object.fromEntries(
  Object.entries(schema.properties)
    .filter(([, node]) => Object.hasOwn(node, "default"))
    .map(([key, node]) => [key, node.default]),
);

function makeProject() {
  const dir = mkdtempSync(join(tmpdir(), "improvement-config-schema-"));
  const conv = join(dir, "docs", "conventions");
  mkdirSync(conv, { recursive: true });
  return {
    dir,
    writeTeam: (yaml) => writeFileSync(join(conv, "improvement.yaml"), yaml, "utf8"),
    writeLocal: (yaml) => writeFileSync(join(conv, "improvement.local.yaml"), yaml, "utf8"),
    cleanup: () => rmSync(dir, { recursive: true, force: true }),
  };
}

test("schema defines optional find_stage2_lane_cap and find_dismissal_breaker_percent with bounds and defaults", () => {
  assert.equal(schema.additionalProperties, false);
  assert.equal(schema.required, undefined);

  assert.deepEqual(
    {
      type: schema.properties.find_stage2_lane_cap.type,
      minimum: schema.properties.find_stage2_lane_cap.minimum,
      maximum: schema.properties.find_stage2_lane_cap.maximum,
      default: schema.properties.find_stage2_lane_cap.default,
    },
    { type: "integer", minimum: 1, maximum: 10, default: 3 },
  );

  assert.deepEqual(
    {
      type: schema.properties.find_dismissal_breaker_percent.type,
      minimum: schema.properties.find_dismissal_breaker_percent.minimum,
      maximum: schema.properties.find_dismissal_breaker_percent.maximum,
      default: schema.properties.find_dismissal_breaker_percent.default,
    },
    { type: "integer", minimum: 5, maximum: 100, default: 15 },
  );
});

test("zero-config and configs without the two new keys validate cleanly and preserve defaults", () => {
  const project = makeProject();
  try {
    const empty = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(empty.layers.flatMap((layer) => layer.errors), []);
    assert.equal(empty.values.find_stage2_lane_cap, 3);
    assert.equal(empty.values.find_dismissal_breaker_percent, 15);
    assert.equal(empty.provenance.find_stage2_lane_cap, "defaults");
    assert.equal(empty.provenance.find_dismissal_breaker_percent, "defaults");

    project.writeTeam(
      [
        'churn_window: "60 days ago"',
        "find_open_item_cap: 4",
        "find_suppress_dismissed: true",
      ].join("\n") + "\n",
    );
    const legacy = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(legacy.layers.flatMap((layer) => layer.errors), []);
    assert.equal(legacy.values.churn_window, "60 days ago");
    assert.equal(legacy.provenance.churn_window, "team");
    assert.equal(legacy.values.find_stage2_lane_cap, 3);
    assert.equal(legacy.provenance.find_stage2_lane_cap, "defaults");
    assert.equal(legacy.values.find_dismissal_breaker_percent, 15);
    assert.equal(legacy.provenance.find_dismissal_breaker_percent, "defaults");
  } finally {
    project.cleanup();
  }
});

test("valid values for find_stage2_lane_cap and find_dismissal_breaker_percent resolve with layer provenance across all four layers", () => {
  const project = makeProject();
  try {
    const fromUser = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
      userConfig: {
        find_stage2_lane_cap: "1",
        find_dismissal_breaker_percent: "5",
      },
    });
    assert.deepEqual(fromUser.layers.flatMap((layer) => layer.errors), []);
    assert.equal(fromUser.values.find_stage2_lane_cap, 1);
    assert.equal(fromUser.provenance.find_stage2_lane_cap, "userConfig");
    assert.equal(fromUser.values.find_dismissal_breaker_percent, 5);
    assert.equal(fromUser.provenance.find_dismissal_breaker_percent, "userConfig");

    project.writeTeam("find_stage2_lane_cap: 10\nfind_dismissal_breaker_percent: 100\n");
    const fromTeam = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
      userConfig: {
        find_stage2_lane_cap: "2",
        find_dismissal_breaker_percent: "20",
      },
    });
    assert.deepEqual(fromTeam.layers.flatMap((layer) => layer.errors), []);
    assert.equal(fromTeam.values.find_stage2_lane_cap, 10);
    assert.equal(fromTeam.provenance.find_stage2_lane_cap, "team");
    assert.equal(fromTeam.values.find_dismissal_breaker_percent, 100);
    assert.equal(fromTeam.provenance.find_dismissal_breaker_percent, "team");

    project.writeLocal("find_stage2_lane_cap: 6\nfind_dismissal_breaker_percent: 25\n");
    const fromLocal = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
      userConfig: {
        find_stage2_lane_cap: "2",
        find_dismissal_breaker_percent: "20",
      },
    });
    assert.deepEqual(fromLocal.layers.flatMap((layer) => layer.errors), []);
    assert.equal(fromLocal.values.find_stage2_lane_cap, 6);
    assert.equal(fromLocal.provenance.find_stage2_lane_cap, "local");
    assert.equal(fromLocal.values.find_dismissal_breaker_percent, 25);
    assert.equal(fromLocal.provenance.find_dismissal_breaker_percent, "local");
  } finally {
    project.cleanup();
  }
});

test("out-of-range, non-integer, and unknown keys are rejected by the schema", () => {
  const project = makeProject();
  try {
    const invalidCases = [
      ["find_stage2_lane_cap below min", "find_stage2_lane_cap: 0\n", "find_stage2_lane_cap", /at least 1/],
      ["find_stage2_lane_cap negative", "find_stage2_lane_cap: -2\n", "find_stage2_lane_cap", /at least 1/],
      ["find_stage2_lane_cap above max", "find_stage2_lane_cap: 11\n", "find_stage2_lane_cap", /at most 10/],
      ["find_stage2_lane_cap float", "find_stage2_lane_cap: 3.5\n", "find_stage2_lane_cap", /expected integer/],
      ["find_stage2_lane_cap string", 'find_stage2_lane_cap: "3"\n', "find_stage2_lane_cap", /expected integer/],
      ["find_dismissal_breaker_percent below min", "find_dismissal_breaker_percent: 4\n", "find_dismissal_breaker_percent", /at least 5/],
      ["find_dismissal_breaker_percent zero", "find_dismissal_breaker_percent: 0\n", "find_dismissal_breaker_percent", /at least 5/],
      ["find_dismissal_breaker_percent above max", "find_dismissal_breaker_percent: 101\n", "find_dismissal_breaker_percent", /at most 100/],
      ["find_dismissal_breaker_percent float", "find_dismissal_breaker_percent: 15.5\n", "find_dismissal_breaker_percent", /expected integer/],
      ["find_dismissal_breaker_percent boolean", "find_dismissal_breaker_percent: false\n", "find_dismissal_breaker_percent", /expected integer/],
      ["unknown key rejected", "find_nonexistent_knob: 1\n", "find_nonexistent_knob", /unknown key/],
    ];

    for (const [label, yaml, expectedKey, pattern] of invalidCases) {
      project.writeTeam(yaml);
      const { layers } = readLayers({
        plugin: "improvement",
        projectRoot: project.dir,
        schema,
      });
      const team = layers.find((layer) => layer.name === "team");
      assert.ok(team.errors.length > 0, `${label}: expected schema error`);
      assert.ok(team.error_keys.includes(expectedKey), `${label}: expected error key ${expectedKey}, got ${JSON.stringify(team.error_keys)}`);
      assert.match(team.errors[0], pattern, label);

      const resolved = resolve({
        plugin: "improvement",
        projectRoot: project.dir,
        schema,
        defaults: DEFAULTS,
      });
      assert.equal(resolved.values.find_stage2_lane_cap, 3, `${label}: falls back to default find_stage2_lane_cap`);
      assert.equal(resolved.values.find_dismissal_breaker_percent, 15, `${label}: falls back to default find_dismissal_breaker_percent`);
    }

    const badUser = readLayers({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      userConfig: {
        find_stage2_lane_cap: "99",
        find_dismissal_breaker_percent: "2",
      },
    });
    const userLayer = badUser.layers.find((layer) => layer.name === "userConfig");
    assert.deepEqual(userLayer.error_keys, ["find_stage2_lane_cap", "find_dismissal_breaker_percent"]);
  } finally {
    project.cleanup();
  }
});

test("plugin.json userConfig keys stay aligned with improvement.schema.json bounds and setup/SKILL.md", () => {
  const userConfig = manifest.userConfig ?? {};
  for (const key of ["find_stage2_lane_cap", "find_dismissal_breaker_percent"]) {
    assert.ok(Object.hasOwn(userConfig, key), `plugin.json userConfig must declare ${key}`);
    assert.equal(userConfig[key].type, "number", `${key} userConfig type`);
    assert.equal(userConfig[key].min, schema.properties[key].minimum, `${key} min matches schema`);
    assert.equal(userConfig[key].max, schema.properties[key].maximum, `${key} max matches schema`);
    assert.equal("default" in userConfig[key], false, `${key} omits manifest default so unset falls through`);
  }

  for (const key of Object.keys(userConfig)) {
    assert.ok(
      setupSkill.includes(`\${user_config.${key}}`),
      `skills/setup/SKILL.md must reference \${user_config.${key}}`,
    );
  }
});
