import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative, sep } from "node:path";
import { describe, it } from "node:test";

import { runValidation } from "../validate-plugin-contracts.mjs";
import {
  checkOptionUsage,
  findUnusedDeclaredConfigKeys,
  flattenSchemaLeafKeys,
  hasConfigCascadeCapability,
  USAGE_BASELINE,
} from "./option-usage.mjs";

function makeUsageFixture({ manifests, extraFiles = {}, baseline, base } = {}) {
  const root = mkdtempSync(join(tmpdir(), "option-usage-unit-"));
  const write = (rel, content) => {
    const full = join(root, ...rel.split("/"));
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, content, "utf8");
    return full;
  };

  if (baseline !== undefined) write(USAGE_BASELINE, baseline);

  const pluginFiles = [];
  for (const [plugin, manifest] of Object.entries(manifests)) {
    pluginFiles.push(
      write(`plugins/${plugin}/.claude-plugin/plugin.json`, JSON.stringify(manifest)),
    );
  }
  for (const [rel, content] of Object.entries(extraFiles)) {
    const full = write(rel, content);
    if (rel.startsWith("plugins/")) pluginFiles.push(full);
  }

  const pluginRoot = join(root, "plugins");
  const cache = new Map();
  const ctx = {
    root,
    pluginRoot,
    pluginFiles,
    pluginManifests: pluginFiles.filter((p) => p.endsWith(`${sep}.claude-plugin${sep}plugin.json`)),
    filesIn: (dir) => pluginFiles.filter((p) => p.startsWith(dir + sep)),
    pluginPathParts: (p) => relative(pluginRoot, p).split(sep),
    read: (p) => {
      if (!cache.has(p)) cache.set(p, readFileSync(p, "utf8"));
      return cache.get(p);
    },
    formatPath: (p, message) => `${relative(root, p).split(sep).join("/")}: ${message}`,
    base: base ?? {
      baseSha: null,
      baseRefLabel: null,
      readBaseFile: () => null,
    },
  };
  return { root, ctx, cleanup: () => rmSync(root, { recursive: true, force: true }) };
}

describe("pure helpers", () => {
  it("flattens nested JSON schema leaf keys with underscores", () => {
    const leaves = flattenSchemaLeafKeys({
      type: "object",
      properties: {
        provider: {
          type: "object",
          properties: {
            uses: {
              type: "object",
              properties: {
                task: {
                  type: "object",
                  properties: { mode: { type: "string" } },
                },
              },
            },
          },
        },
        top_level: { type: "boolean" },
      },
    });
    assert.deepEqual(
      [...leaves].sort((a, b) => a.localeCompare(b)),
      ["provider_uses_task_mode", "top_level"],
    );
  });

  it("detects config-cascade capability only when all manifest userConfig keys are forwarded", () => {
    assert.equal(
      hasConfigCascadeCapability(['import { resolve } from "./config-cascade.mjs";']),
      false,
    );
    assert.equal(
      hasConfigCascadeCapability([
        'import { resolve } from "./config-cascade.mjs";\nreadOperatorOptions(install, files, ["branding"]);',
      ]),
      false,
    );
    assert.equal(
      hasConfigCascadeCapability([
        'import { resolve } from "./config-cascade.mjs";\nconst keys = Object.keys(manifest.userConfig);\nreadOperatorOptions(install, files, keys);',
      ]),
      true,
    );
  });

  it("enforces identifier boundaries on CLAUDE_PLUGIN_OPTION_* and explicit tokens in markdown", () => {
    const unused = findUnusedDeclaredConfigKeys(
      ["env_key", "enabled", "tpl_key", "bare_key", "upper_key", "cascade_key", "medium"],
      {
        codeTexts: [
          'echo "$CLAUDE_PLUGIN_OPTION_ENV_KEY"',
          'echo "$CLAUDE_PLUGIN_OPTION_ENABLED_EXTRA"',
          "const value = userConfig.bare_key;",
          '{"run_if_unset_or_true": "UPPER_KEY"}',
        ],
        markdownTexts: [
          `Use \${user_config.tpl_key}`,
          "Set severity to medium when reviewing findings.",
        ],
        dynamicSchemaLeafKeys: new Set(["cascade_key"]),
      },
    );
    assert.deepEqual(unused, ["enabled", "medium"]);
  });
});

describe("checkOptionUsage", () => {
  it("passes all five consumption patterns (env, template, bare, uppercase, bundled lib, config-cascade)", () => {
    const fx = makeUsageFixture({
      manifests: {
        alpha: {
          name: "alpha",
          userConfig: {
            env_opt: { type: "boolean", default: true },
            tpl_opt: { type: "string", default: "a" },
            bare_opt: { type: "string", default: "b" },
            prereq_opt: { type: "boolean", default: true },
            bundled_opt: { type: "boolean", default: false },
          },
        },
        beta: {
          name: "beta",
          userConfig: {
            runner_uses_mode: { type: "string", default: "read-only" },
          },
        },
      },
      extraFiles: {
        "plugins/alpha/hooks/run.sh": `echo "\${CLAUDE_PLUGIN_OPTION_ENV_OPT:-true}"\n`,
        "plugins/alpha/skills/main/SKILL.md": `Mode: \${user_config.tpl_opt}\n`,
        "plugins/alpha/hooks/register.tsx": "export const read = (cfg) => cfg.bare_opt;\n",
        "plugins/alpha/prerequisites.json":
          '{"session_probe":{"run_if_unset_or_true":"PREREQ_OPT"}}\n',
        "lib/shared-runner.mjs":
          "export const flag = process.env.CLAUDE_PLUGIN_OPTION_BUNDLED_OPT;\n",
        "scripts/plugin-bundles.txt": "lib/shared-runner.mjs plugins/alpha/lib/shared-runner.mjs\n",
        "plugins/beta/scripts/config.mjs":
          'import { resolve } from "../lib/config-cascade.mjs";\nconst keys = Object.keys(readJson(".claude-plugin/plugin.json").userConfig);\nreadOperatorOptions(a, b, keys);\nresolve({});\n',
        "plugins/beta/schemas/beta.schema.json": JSON.stringify({
          type: "object",
          properties: {
            runner: {
              type: "object",
              properties: {
                uses: {
                  type: "object",
                  properties: { mode: { type: "string" } },
                },
              },
            },
          },
        }),
      },
    });
    try {
      const result = checkOptionUsage(fx.ctx);
      assert.deepEqual(result.failures, []);
    } finally {
      fx.cleanup();
    }
  });

  it("rejects keys mentioned only in docs, tests/fixtures dirs, markdown prose, prefix collisions, or fixed-subset cascade", () => {
    const fx = makeUsageFixture({
      manifests: {
        demo: {
          name: "demo",
          userConfig: {
            orphan_key: { type: "boolean", default: false },
            helper_only: { type: "string", default: "x" },
            fixture_only: { type: "string", default: "y" },
            enabled: { type: "boolean", default: true },
            medium: { type: "string", default: "html" },
            unread_schema_key: { type: "string", default: "z" },
          },
        },
      },
      extraFiles: {
        "plugins/demo/README.md": "Documents orphan_key and CLAUDE_PLUGIN_OPTION_ORPHAN_KEY.\n",
        "plugins/demo/CHANGELOG.md": "- Added orphan_key.\n",
        "plugins/demo/hooks/check.test.sh": "CLAUDE_PLUGIN_OPTION_ORPHAN_KEY=true\n",
        "plugins/demo/skills/run/evals/evals.json": `{"prompt":"\${user_config.orphan_key}"}\n`,
        "plugins/demo/tests/support/helper.mjs":
          "export const x = process.env.CLAUDE_PLUGIN_OPTION_HELPER_ONLY;\n",
        "plugins/demo/tests/fixtures/settings.json": '{"fixture_only": "val"}\n',
        "plugins/demo/hooks/prefix.sh": 'echo "$CLAUDE_PLUGIN_OPTION_ENABLED_EXTRA"\n',
        "plugins/demo/skills/audit/SKILL.md": "Report medium severity findings cleanly.\n",
        "plugins/demo/scripts/subset.mjs":
          'import { resolve } from "../lib/config-cascade.mjs";\nreadOperatorOptions(a, b, ["other"]);\nresolve({});\n',
        "plugins/demo/schemas/demo.schema.json": JSON.stringify({
          type: "object",
          properties: { unread_schema_key: { type: "string" } },
        }),
      },
    });
    try {
      const result = checkOptionUsage(fx.ctx);
      for (const key of [
        "orphan_key",
        "helper_only",
        "fixture_only",
        "enabled",
        "medium",
        "unread_schema_key",
      ]) {
        assert.ok(
          result.failures.some((f) => f.includes(`userConfig "${key}" is not read by any file`)),
          `expected failure for ${key}`,
        );
      }
      assert.equal(result.failures.length, 6);
      assert.match(result.failures[0], /Fix: read CLAUDE_PLUGIN_OPTION_/u);
      assert.match(result.failures[0], /Not a fix: /u);
    } finally {
      fx.cleanup();
    }
  });

  it("enforces shrink-only baseline: allows held rows, blocks added rows, and flags stale/malformed rows", () => {
    const fx = makeUsageFixture({
      manifests: {
        alpha: {
          name: "alpha",
          userConfig: {
            held_key: { type: "boolean", default: false },
            added_key: { type: "boolean", default: false },
            wired_key: { type: "boolean", default: true },
          },
        },
      },
      extraFiles: {
        "plugins/alpha/hooks/run.sh": 'echo "$CLAUDE_PLUGIN_OPTION_WIRED_KEY"\n',
      },
      baseline: [
        "# fixture baseline",
        "alpha/held_key",
        "alpha/added_key",
        "alpha/wired_key",
        "alpha/removed_key",
        "bad-row-without-slash",
      ].join("\n"),
      base: {
        baseSha: "abc123",
        baseRefLabel: "origin/main",
        readBaseFile: (p) => (p === USAGE_BASELINE ? "alpha/held_key\n" : null),
      },
    });
    try {
      const result = checkOptionUsage(fx.ctx);
      assert.ok(
        result.failures.some(
          (f) => f.includes("malformed row") && f.includes("bad-row-without-slash"),
        ),
      );
      assert.ok(
        result.failures.some((f) =>
          f.includes("row alpha/added_key is not in the base copy at origin/main"),
        ),
      );
      assert.ok(
        result.failures.some((f) =>
          f.includes("stale row for alpha/wired_key: plugin code now reads that key"),
        ),
      );
      assert.ok(
        result.failures.some((f) =>
          f.includes("stale row for alpha/removed_key: no plugin declares that key now"),
        ),
      );
      assert.ok(!result.failures.some((f) => f.includes('userConfig "held_key" is not read')));
    } finally {
      fx.cleanup();
    }
  });

  it("runs end-to-end through runValidation, failing unread keys while passing wired keys", () => {
    const fx = makeUsageFixture({
      manifests: {
        usefix: {
          name: "usefix",
          version: "0.1.0",
          license: "MIT",
          description: "End-to-end option usage fixture",
          userConfig: {
            wired_key: { type: "boolean", title: "Wired key", default: true },
            orphan_key: { type: "boolean", title: "Orphan key", default: false },
          },
        },
      },
      extraFiles: {
        "schemas/plugin-option-naming/shared-options.json": "{}\n",
        "scripts/org-agnosticism-tokens.txt": [
          "fleet-id example-fleet-id",
          "fleet-key example-fleet-key",
          "setup example-setup",
          "autonomy example-autonomy",
          "github example-github",
        ].join("\n"),
        "plugins/usefix/hooks/run.sh": `#!/usr/bin/env bash\necho "\${CLAUDE_PLUGIN_OPTION_WIRED_KEY:-true}"\n`,
        "plugins/usefix/README.md": "Documents orphan_key and CLAUDE_PLUGIN_OPTION_ORPHAN_KEY.\n",
      },
    });
    try {
      const { result } = runValidation({ root: fx.root, env: {} });
      assert.ok(
        result.failures.some((f) =>
          f.includes(
            'userConfig "orphan_key" is not read by any file in plugins/usefix/ or its bundled lib/ modules. Fix: read CLAUDE_PLUGIN_OPTION_ORPHAN_KEY',
          ),
        ),
      );
      assert.ok(!result.failures.some((f) => f.includes('userConfig "wired_key" is not read')));
    } finally {
      fx.cleanup();
    }
  });
});
