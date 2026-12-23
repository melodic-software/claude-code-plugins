import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { readLayers, resolve } from "../lib/config-cascade.mjs";

const SCHEMA_PATH = fileURLToPath(new URL("../schemas/improvement.schema.json", import.meta.url));
const MANIFEST_PATH = fileURLToPath(new URL("../.claude-plugin/plugin.json", import.meta.url));
const SETUP_SKILL_PATH = fileURLToPath(new URL("../skills/setup/SKILL.md", import.meta.url));
const FIND_SKILL_PATH = fileURLToPath(new URL("../skills/find/SKILL.md", import.meta.url));
const TOPOLOGY_CONTEXT_PATH = fileURLToPath(
  new URL("../skills/find/context/cross-repo-topology.md", import.meta.url),
);
const CONFIG_REF_PATH = fileURLToPath(new URL("../reference/config.md", import.meta.url));

const schema = JSON.parse(readFileSync(SCHEMA_PATH, "utf8"));
const manifest = JSON.parse(readFileSync(MANIFEST_PATH, "utf8"));
const setupSkill = readFileSync(SETUP_SKILL_PATH, "utf8");
const findSkill = readFileSync(FIND_SKILL_PATH, "utf8");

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

test("schema defines optional find_dismissal_breaker_percent with bounds and default", () => {
  assert.equal(schema.additionalProperties, false);
  assert.equal(schema.required, undefined);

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

test("zero-config and configs without find_dismissal_breaker_percent validate cleanly and preserve defaults", () => {
  const project = makeProject();
  try {
    const empty = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(empty.layers.flatMap((layer) => layer.errors), []);
    assert.equal(empty.values.find_dismissal_breaker_percent, 15);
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
    assert.equal(legacy.values.find_dismissal_breaker_percent, 15);
    assert.equal(legacy.provenance.find_dismissal_breaker_percent, "defaults");
  } finally {
    project.cleanup();
  }
});

test("valid values for find_dismissal_breaker_percent resolve with layer provenance across all four layers", () => {
  const project = makeProject();
  try {
    const fromUser = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
      userConfig: {
        find_dismissal_breaker_percent: "5",
      },
    });
    assert.deepEqual(fromUser.layers.flatMap((layer) => layer.errors), []);
    assert.equal(fromUser.values.find_dismissal_breaker_percent, 5);
    assert.equal(fromUser.provenance.find_dismissal_breaker_percent, "userConfig");

    project.writeTeam("find_dismissal_breaker_percent: 100\n");
    const fromTeam = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
      userConfig: {
        find_dismissal_breaker_percent: "20",
      },
    });
    assert.deepEqual(fromTeam.layers.flatMap((layer) => layer.errors), []);
    assert.equal(fromTeam.values.find_dismissal_breaker_percent, 100);
    assert.equal(fromTeam.provenance.find_dismissal_breaker_percent, "team");

    project.writeLocal("find_dismissal_breaker_percent: 25\n");
    const fromLocal = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
      userConfig: {
        find_dismissal_breaker_percent: "20",
      },
    });
    assert.deepEqual(fromLocal.layers.flatMap((layer) => layer.errors), []);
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
      ["find_dismissal_breaker_percent below min", "find_dismissal_breaker_percent: 4\n", "find_dismissal_breaker_percent", /at least 5/],
      ["find_dismissal_breaker_percent zero", "find_dismissal_breaker_percent: 0\n", "find_dismissal_breaker_percent", /at least 5/],
      ["find_dismissal_breaker_percent negative", "find_dismissal_breaker_percent: -5\n", "find_dismissal_breaker_percent", /at least 5/],
      ["find_dismissal_breaker_percent above max", "find_dismissal_breaker_percent: 101\n", "find_dismissal_breaker_percent", /at most 100/],
      ["find_dismissal_breaker_percent float", "find_dismissal_breaker_percent: 15.5\n", "find_dismissal_breaker_percent", /expected integer/],
      ["find_dismissal_breaker_percent string", 'find_dismissal_breaker_percent: "15"\n', "find_dismissal_breaker_percent", /expected integer/],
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
      assert.equal(resolved.values.find_dismissal_breaker_percent, 15, `${label}: falls back to default find_dismissal_breaker_percent`);
    }

    const badUser = readLayers({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      userConfig: {
        find_dismissal_breaker_percent: "2",
      },
    });
    const userLayer = badUser.layers.find((layer) => layer.name === "userConfig");
    assert.deepEqual(userLayer.error_keys, ["find_dismissal_breaker_percent"]);
  } finally {
    project.cleanup();
  }
});

test("plugin.json userConfig keys stay aligned with improvement.schema.json bounds, setup/SKILL.md, and find/SKILL.md", () => {
  const userConfig = manifest.userConfig ?? {};
  const key = "find_dismissal_breaker_percent";
  assert.ok(Object.hasOwn(userConfig, key), `plugin.json userConfig must declare ${key}`);
  assert.equal(userConfig[key].type, "number", `${key} userConfig type`);
  assert.equal(userConfig[key].min, schema.properties[key].minimum, `${key} min matches schema`);
  assert.equal(userConfig[key].max, schema.properties[key].maximum, `${key} max matches schema`);
  assert.equal("default" in userConfig[key], false, `${key} omits manifest default so unset falls through`);

  for (const optionKey of Object.keys(userConfig)) {
    assert.ok(
      setupSkill.includes(`\${user_config.${optionKey}}`),
      `skills/setup/SKILL.md must reference \${user_config.${optionKey}}`,
    );
    assert.ok(
      findSkill.includes(`\${user_config.${optionKey}}`),
      `skills/find/SKILL.md must reference \${user_config.${optionKey}}`,
    );
  }
});

test("schema validates shared_owners and topology_boundaries and rejects malformed owner/repo or escaping manifest_path", () => {
  assert.ok(Object.hasOwn(schema.properties, "shared_owners"));
  assert.ok(Object.hasOwn(schema.properties, "topology_boundaries"));

  const project = makeProject();
  try {
    project.writeTeam(
      [
        "shared_owners:",
        "  standards_sync:",
        "    repo: example-org/standards",
        "    manifest_path: manifests/sync.yaml",
        "  shared_ci: example-org/shared-ci",
        "  shared_packages: example-org/shared-packages",
        "  cross_repo_hub: example-org/hub",
        "  governance_iac: example-org/iac",
        "topology_boundaries:",
        "  do_not_merge:",
        "    - repos:",
        "        - example-org/public-sdk",
        "        - example-org/private-billing",
        '      reason: "Keep public and private boundaries separate."',
      ].join("\n") + "\n",
    );
    const resolved = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(resolved.layers.flatMap((layer) => layer.errors), []);
    assert.equal(resolved.values.shared_owners.shared_ci, "example-org/shared-ci");
    assert.equal(resolved.values.shared_owners.standards_sync.manifest_path, "manifests/sync.yaml");
    assert.equal(resolved.values.topology_boundaries.do_not_merge.length, 1);

    project.writeTeam("shared_owners:\n  unknown_role: example-org/repo\n");
    const badRole = readLayers({ plugin: "improvement", projectRoot: project.dir, schema });
    assert.ok(badRole.layers.find((l) => l.name === "team").errors.length > 0);
  } finally {
    project.cleanup();
  }

  const probe = spawnSync("check-jsonschema", ["--version"], { encoding: "utf8" });
  if (probe.status !== 0) return;

  const tmp = mkdtempSync(join(tmpdir(), "improvement-jsonschema-"));
  try {
    const checkDoc = (name, obj) => {
      const p = join(tmp, `${name}.json`);
      writeFileSync(p, JSON.stringify(obj), "utf8");
      return spawnSync("check-jsonschema", ["--schemafile", SCHEMA_PATH, p], { encoding: "utf8" });
    };

    assert.equal(checkDoc("zero-config", {}).status, 0, "empty object is valid");
    assert.equal(
      checkDoc("valid-full", {
        shared_owners: {
          standards_sync: { repo: "acme/standards", manifest_path: "sync/manifest.yaml" },
          shared_ci: "acme/ci",
          shared_packages: null,
          cross_repo_hub: {},
          governance_iac: "acme/iac",
        },
        topology_boundaries: {
          do_not_merge: [
            { repos: ["acme/public-a", "acme/private-b"], reason: "visibility boundary" },
          ],
        },
      }).status,
      0,
      "valid shared_owners + opt-outs + topology_boundaries validate",
    );
    assert.notEqual(
      checkDoc("bad-owner-repo", { shared_owners: { shared_ci: "not-a-repo" } }).status,
      0,
      "repo without owner/name slash is rejected",
    );
    assert.notEqual(
      checkDoc("parent-traversal", {
        shared_owners: { standards_sync: { repo: "acme/standards", manifest_path: "../escape.yaml" } },
      }).status,
      0,
      "manifest_path with .. traversal is rejected",
    );
    assert.notEqual(
      checkDoc("abs-manifest-path", {
        shared_owners: { standards_sync: { repo: "acme/standards", manifest_path: "/etc/passwd" } },
      }).status,
      0,
      "absolute manifest_path is rejected",
    );
    assert.notEqual(
      checkDoc("single-repo-boundary", {
        topology_boundaries: { do_not_merge: [{ repos: ["acme/only-one"], reason: "invalid" }] },
      }).status,
      0,
      "do_not_merge with fewer than 2 repos is rejected",
    );
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});

test("cross-repo-topology context defines 2+-repo gate, standards_repository fallback, opt-out precedence, 7 fail-closed veto gates, and human_gated routing", () => {
  const text = readFileSync(TOPOLOGY_CONTEXT_PATH, "utf8");
  const configRef = readFileSync(CONFIG_REF_PATH, "utf8");
  assert.match(text, /two or more repositories/i);
  assert.match(text, /standards_repository/);
  assert.match(text, /explicit opt-out/i);
  assert.match(text, /only\s+when\s+`shared_owners\.standards_sync`\s+is\s+absent/i);
  assert.match(text, /never.*opted out/is);
  assert.match(configRef, /explicit opt-out suppresses/i);
  assert.match(text, /visibility-unknown/);
  assert.match(text, /fail closed/i);
  assert.match(text, /do_not_merge/);
  assert.match(text, /cross_repo_hub/);
  assert.match(text, /human_gated:\s*true/);
  assert.ok(findSkill.includes("context/cross-repo-topology.md"));
});

test("standards_sync opt-out forms clear inherited team repo and topology_boundaries.do_not_merge unions across team and local layers", () => {
  const project = makeProject();
  try {
    const absent = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(absent.layers.flatMap((l) => l.errors), []);
    assert.equal(absent.values.shared_owners, undefined);

    project.writeTeam(
      [
        "shared_owners:",
        "  standards_sync:",
        "    repo: example-org/standards",
        "    manifest_path: manifests/sync.yaml",
        "  shared_ci: example-org/shared-ci",
        "topology_boundaries:",
        "  do_not_merge:",
        "    - repos:",
        "        - example-org/public-sdk",
        "        - example-org/private-billing",
        '      reason: "team boundary"',
      ].join("\n") + "\n",
    );

    project.writeLocal("shared_owners:\n  standards_sync: null\n");
    const optedNull = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(optedNull.layers.flatMap((l) => l.errors), []);
    assert.equal(optedNull.values.shared_owners.standards_sync, null);
    assert.equal(optedNull.provenance["shared_owners.standards_sync"], "local");
    assert.equal(optedNull.provenance["shared_owners.standards_sync.repo"], undefined);
    assert.equal(optedNull.values.shared_owners.shared_ci, "example-org/shared-ci");

    project.writeLocal("shared_owners:\n  standards_sync:\n");
    const optedEmptyBody = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(optedEmptyBody.layers.flatMap((l) => l.errors), []);
    assert.equal(optedEmptyBody.values.shared_owners.standards_sync, null);
    assert.equal(optedEmptyBody.provenance["shared_owners.standards_sync"], "local");
    assert.equal(optedEmptyBody.provenance["shared_owners.standards_sync.repo"], undefined);

    const emptyObjProject = makeProject();
    try {
      const optedEmptyObject = resolve({
        plugin: "improvement",
        projectRoot: emptyObjProject.dir,
        schema,
        defaults: { ...DEFAULTS, shared_owners: { standards_sync: {} } },
      });
      assert.deepEqual(optedEmptyObject.layers.flatMap((l) => l.errors), []);
      assert.deepEqual(optedEmptyObject.values.shared_owners.standards_sync, {});
      assert.equal(optedEmptyObject.provenance["shared_owners.standards_sync"], "defaults");
      assert.equal(optedEmptyObject.provenance["shared_owners.standards_sync.repo"], undefined);
    } finally {
      emptyObjProject.cleanup();
    }

    project.writeLocal(
      [
        "shared_owners:",
        "  standards_sync:",
        "    repo: null",
        "topology_boundaries:",
        "  do_not_merge:",
        "    - repos:",
        "        - example-org/docs",
        "        - example-org/runtime",
        '      reason: "local boundary"',
      ].join("\n") + "\n",
    );
    const optedOutAndUnioned = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(optedOutAndUnioned.layers.flatMap((l) => l.errors), []);
    assert.equal(optedOutAndUnioned.values.shared_owners.standards_sync.repo, null);
    assert.equal(optedOutAndUnioned.provenance["shared_owners.standards_sync.repo"], "local");
    assert.deepEqual(optedOutAndUnioned.values.topology_boundaries.do_not_merge, [
      {
        repos: ["example-org/public-sdk", "example-org/private-billing"],
        reason: "team boundary",
      },
      {
        repos: ["example-org/docs", "example-org/runtime"],
        reason: "local boundary",
      },
    ]);
    assert.deepEqual(optedOutAndUnioned.provenance["topology_boundaries.do_not_merge"], ["team", "local"]);

    project.writeLocal("topology_boundaries:\n  do_not_merge: []\n");
    const emptyLocalBoundary = resolve({
      plugin: "improvement",
      projectRoot: project.dir,
      schema,
      defaults: DEFAULTS,
    });
    assert.deepEqual(emptyLocalBoundary.layers.flatMap((l) => l.errors), []);
    assert.deepEqual(emptyLocalBoundary.values.topology_boundaries.do_not_merge, [
      {
        repos: ["example-org/public-sdk", "example-org/private-billing"],
        reason: "team boundary",
      },
    ]);
  } finally {
    project.cleanup();
  }

  const probe = spawnSync("check-jsonschema", ["--version"], { encoding: "utf8" });
  if (probe.status !== 0) return;

  const tmp = mkdtempSync(join(tmpdir(), "improvement-optout-"));
  try {
    for (const [name, value] of [
      ["optout-null", null],
      ["optout-empty", {}],
      ["optout-repo-null", { repo: null }],
    ]) {
      const p = join(tmp, `${name}.json`);
      writeFileSync(p, JSON.stringify({ shared_owners: { standards_sync: value } }), "utf8");
      const res = spawnSync("check-jsonschema", ["--schemafile", SCHEMA_PATH, p], { encoding: "utf8" });
      assert.equal(res.status, 0, `${name} validates against schema: ${res.stderr}`);
    }
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
});
