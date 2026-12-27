import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, relative, sep } from "node:path";
import { describe, it } from "node:test";

import {
  checkOptionNaming,
  optionDescriptionProblems,
  optionTitleProblems,
} from "./option-naming.mjs";

function makeOptionFixture({
  manifests,
  baseline,
  sharedOptions = {},
  catalog = null,
  extraFiles = {},
  base,
} = {}) {
  const root = mkdtempSync(join(tmpdir(), "option-naming-unit-"));
  const write = (rel, content) => {
    const full = join(root, ...rel.split("/"));
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, content, "utf8");
    return full;
  };

  write("schemas/plugin-option-naming/shared-options.json", `${JSON.stringify(sharedOptions)}\n`);
  if (baseline !== undefined) {
    write("scripts/plugin-option-title-baseline.txt", baseline);
  }
  const marketplacePath = join(root, ".claude-plugin", "marketplace.json");
  if (catalog !== null) {
    write(".claude-plugin/marketplace.json", JSON.stringify({ plugins: catalog }));
  }

  const pluginFiles = [];
  for (const [plugin, manifest] of Object.entries(manifests)) {
    pluginFiles.push(
      write(`plugins/${plugin}/.claude-plugin/plugin.json`, JSON.stringify(manifest)),
    );
  }
  for (const [rel, content] of Object.entries(extraFiles)) {
    pluginFiles.push(write(rel, content));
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
    formatPath: (p, msg) => `${relative(root, p)}: ${msg}`,
    marketplacePath,
    catalogEntries: catalog,
    base: base ?? {
      baseSha: null,
      baseRefLabel: null,
      notices: [],
      failures: [],
      readBaseFile: () => null,
      diffNameOnly: () => [],
    },
  };
  return { root, ctx };
}

describe("option title and description helpers", () => {
  it("flags sentence case, plugin-name prefix, and boolean toggle words while allowing proper nouns", () => {
    assert.deepEqual(
      optionTitleProblems("demo", { title: "Python binary path", type: "string" }),
      [],
    );
    assert.deepEqual(
      optionTitleProblems("demo", { title: "Use Claude sandbox", type: "boolean" }),
      [],
    );
    assert.ok(
      optionTitleProblems("demo", { title: "Bad Title Case", type: "string" }).includes(
        "not sentence case",
      ),
    );
    assert.ok(
      optionTitleProblems("demo", { title: "SHOUTING mode", type: "string" }).includes(
        "not sentence case",
      ),
    );
    assert.ok(
      optionTitleProblems("demo", { title: "Demo cache path", type: "string" }).includes(
        "opens with the plugin name",
      ),
    );
    assert.ok(
      optionTitleProblems("demo", { title: "Enable telemetry", type: "boolean" }).includes(
        "boolean title uses enable, enabled, toggle, kill switch, or master",
      ),
    );
  });

  it("flags description formatting violations and budget overrun", () => {
    assert.deepEqual(optionDescriptionProblems("Plain concise description."), []);
    const bad = optionDescriptionProblems(
      `${"x".repeat(305)} with \`code\` and *italic* and [link](https://example.com) — dash`,
    );
    assert.ok(bad.some((m) => m.includes("over the 300-character budget")));
    assert.ok(bad.includes("contains a backtick"));
    assert.ok(bad.includes("contains *emphasis*"));
    assert.ok(bad.includes("contains a markdown link"));
    assert.ok(bad.includes("contains an em dash"));
  });
});

describe("checkOptionNaming", () => {
  it("fails displayName, over-limit title, unrendered sibling option, and warns on conflicting titles", () => {
    const { root, ctx } = makeOptionFixture({
      manifests: {
        alpha: {
          name: "alpha",
          displayName: "Alpha",
          userConfig: {
            long_key: {
              title: "A title that is definitely over twenty-eight characters",
              type: "string",
            },
            shared_key: { title: "Cache directory", type: "string" },
          },
        },
        beta: {
          name: "beta",
          userConfig: {
            shared_key: { title: "Temp folder", type: "string" },
          },
        },
      },
      catalog: [{ name: "alpha", displayName: "Alpha" }, { name: "clean" }],
      extraFiles: {
        "plugins/alpha/skills/run/SKILL.md": "---\n---\nNo option rendered here.\n",
        "plugins/alpha/skills/run/reference/extra.md": "Uses ${user_config.shared_key}.\n",
      },
    });

    try {
      const res = checkOptionNaming(ctx);
      assert.ok(res.failures.some((m) => m.includes("plugins must not set displayName")));
      assert.ok(
        res.failures.some((m) => m.includes('plugin entry "alpha" must not set displayName')),
      );
      assert.ok(!res.failures.some((m) => m.includes('plugin entry "clean"')));
      assert.ok(
        res.failures.some(
          (m) =>
            m.includes('userConfig "long_key" title') && m.includes("over the 28-character limit"),
        ),
      );
      assert.ok(
        res.failures.some(
          (m) => m.includes('names option "shared_key"') && m.includes("render it there"),
        ),
      );
      assert.ok(
        res.warnings.some((m) =>
          m.includes('userConfig "shared_key" has different titles across plugins'),
        ),
      );
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("enforces shrink-only title baseline against base and detects stale baseline rows", () => {
    const longTitle = "A grandfathered title that exceeds the limit";
    const { root, ctx } = makeOptionFixture({
      manifests: {
        alpha: {
          name: "alpha",
          userConfig: {
            kept_long: { title: longTitle, type: "string" },
            now_short: { title: "Short title", type: "string" },
          },
        },
      },
      baseline: `alpha/kept_long ${longTitle}\nalpha/now_short Another long old title over limit\nalpha/removed Some old removed title over limit\n`,
      base: {
        baseSha: "1111111111111111111111111111111111111111",
        baseRefLabel: "origin/main",
        notices: [],
        failures: [],
        readBaseFile: () =>
          "alpha/now_short Another long old title over limit\nalpha/removed Some old removed title over limit\n",
      },
    });

    try {
      const res = checkOptionNaming(ctx);
      assert.ok(
        res.failures.some(
          (m) =>
            m.includes(`row alpha/kept_long ${longTitle}`) &&
            m.includes("not in the base copy at origin/main"),
        ),
      );
      assert.ok(
        res.failures.some(
          (m) =>
            m.includes("stale row for alpha/now_short") && m.includes("28 characters or fewer"),
        ),
      );
      assert.ok(
        res.failures.some(
          (m) => m.includes("stale row for alpha/removed") && m.includes("no plugin declares"),
        ),
      );
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
