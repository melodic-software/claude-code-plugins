// test-scope: scripts/plugin-contracts/setup-and-hygiene.mjs scripts/plugin-contracts/context.mjs scripts/org-agnosticism-tokens.txt
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { describe, it } from "node:test";

import { createContext } from "./context.mjs";
import { checkSetupAndHygiene } from "./setup-and-hygiene.mjs";

function writeFixtureFile(root, relPath, content) {
  const fullPath = join(root, relPath);
  mkdirSync(dirname(fullPath), { recursive: true });
  writeFileSync(fullPath, content, "utf8");
}

function makeFixtureRoot() {
  const root = mkdtempSync(join(tmpdir(), "setup-and-hygiene-test-"));
  writeFixtureFile(
    root,
    "scripts/org-agnosticism-tokens.txt",
    [
      "fleet-id @melodic-software\\b",
      "fleet-id example-org/private-infra",
      "fleet-key \\bMELODIC_[A-Z0-9_]+\\b",
      "setup @melodic-software\\b",
      "autonomy melodic-software",
      "github melodic",
      "",
    ].join("\n"),
  );
  writeFixtureFile(
    root,
    "lib/references/config-cascade.md",
    [
      "# Consumer config cascade",
      "",
      "## Implementers",
      "",
      "| `sample` | `.claude/sample.md` |",
      "",
    ].join("\n"),
  );
  writeFixtureFile(root, "docs/plugin-artifact-protocol.md", "# Artifact protocol\n");
  writeFixtureFile(root, "schemas/plugin-option-naming/shared-options.json", "{}\n");
  writeFixtureFile(
    root,
    "plugins/sample/.claude-plugin/plugin.json",
    '{"name":"sample","version":"0.1.0","description":"Fixture"}\n',
  );
  return root;
}

describe("checkSetupAndHygiene org-agnosticism scanning", () => {
  it("accepts the name of a package that a plugin ships, and no other name in that scope", () => {
    const root = makeFixtureRoot();
    try {
      writeFixtureFile(
        root,
        "plugins/sample/vendor/kernel/package.json",
        '{"name":"@melodic-software/kernel"}\n',
      );
      writeFixtureFile(
        root,
        "plugins/sample/reference/shipped.md",
        "Uses `@melodic-software/kernel/read`.\n",
      );
      writeFixtureFile(
        root,
        "plugins/sample/reference/foreign.md",
        "Uses `@melodic-software/kernel-extra`.\n",
      );
      const { failures } = checkSetupAndHygiene(createContext({ root, env: {} }));
      const about = (name) => failures.filter((line) => line.includes(name));
      assert.deepEqual(about("shipped.md"), []);
      assert.equal(about("foreign.md").length, 1);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("blocks fleet-id and fleet-key tokens in plugin skills, plugin reference/, and lib/references/", () => {
    const root = makeFixtureRoot();
    try {
      writeFixtureFile(
        root,
        "plugins/sample/skills/demo/SKILL.md",
        '---\ndescription: "Fixture."\n---\nInstall from @melodic-software.\n',
      );
      writeFixtureFile(
        root,
        "plugins/sample/reference/nested/blocked.md",
        "Reference pointing to example-org/private-infra with MELODIC_SAMPLE_KEY.\n",
      );
      writeFixtureFile(
        root,
        "lib/references/nested/blocked.md",
        "Shared reference mentioning @melodic-software and MELODIC_SHARED_KEY.\n",
      );
      writeFixtureFile(
        root,
        "plugins/sample/reference/nested/allowed.md",
        "Neutral reference prose with no publisher tokens.\n",
      );
      writeFixtureFile(
        root,
        "lib/references/nested/allowed.md",
        "Shared reference prose with neutral guidance.\n",
      );
      writeFixtureFile(
        root,
        "plugins/sample/evals/fixture/reference/sample.md",
        "Eval fixture mentioning @melodic-software is outside skills/ and reference/.\n",
      );

      const ctx = createContext({ root, env: {} });
      assert.deepEqual(ctx.initFailures, []);
      const res = checkSetupAndHygiene(ctx);
      const tokenFailures = res.failures.filter((line) =>
        line.includes("reusable skill and reference content"),
      );

      assert.equal(tokenFailures.length, 5);
      assert.ok(
        tokenFailures.some(
          (line) =>
            line.includes("plugins/sample/skills/demo/SKILL.md") &&
            line.includes("publisher-specific runtime identifiers"),
        ),
      );
      assert.ok(
        tokenFailures.some(
          (line) =>
            line.includes("plugins/sample/reference/nested/blocked.md") &&
            line.includes("publisher-specific runtime identifiers"),
        ),
      );
      assert.ok(
        tokenFailures.some(
          (line) =>
            line.includes("plugins/sample/reference/nested/blocked.md") &&
            line.includes("publisher-prefixed configuration"),
        ),
      );
      assert.ok(
        tokenFailures.some(
          (line) =>
            line.includes("lib/references/nested/blocked.md") &&
            line.includes("publisher-specific runtime identifiers"),
        ),
      );
      assert.ok(
        tokenFailures.some(
          (line) =>
            line.includes("lib/references/nested/blocked.md") &&
            line.includes("publisher-prefixed configuration"),
        ),
      );
      assert.ok(!tokenFailures.some((line) => line.includes("allowed.md")));
      assert.ok(!tokenFailures.some((line) => line.includes("evals/fixture")));
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("allows clean markdown across plugin skills, plugin reference/, and lib/references/", () => {
    const root = makeFixtureRoot();
    try {
      writeFixtureFile(
        root,
        "plugins/sample/skills/demo/SKILL.md",
        '---\ndescription: "Fixture."\n---\nUse neutral documentation.\n',
      );
      writeFixtureFile(
        root,
        "plugins/sample/reference/guide.md",
        "Configure required checks in the target repository ruleset.\n",
      );
      writeFixtureFile(
        root,
        "lib/references/guide.md",
        "Track rollout progress in the automation tracker.\n",
      );

      const ctx = createContext({ root, env: {} });
      assert.deepEqual(ctx.initFailures, []);
      const res = checkSetupAndHygiene(ctx);
      const tokenFailures = res.failures.filter((line) =>
        line.includes("reusable skill and reference content"),
      );
      assert.deepEqual(tokenFailures, []);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
