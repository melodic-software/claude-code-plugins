// test-scope: .github/capabilities/plugin-release/release-planner.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import type { PluginManifestSnapshot } from "./release-planner.ts";
import { bumpSemver, highestBump, planRelease } from "./release-planner.ts";

describe("bumpSemver and highestBump", () => {
  it("computes patch, minor, and major bumps cleanly", () => {
    assert.equal(bumpSemver("1.2.3", "patch"), "1.2.4");
    assert.equal(bumpSemver("1.2.3", "minor"), "1.3.0");
    assert.equal(bumpSemver("1.2.3", "major"), "2.0.0");
    assert.throws(() => bumpSemver("1.2", "patch"), /Invalid semantic version/u);
  });

  it("ranks bump precedence none < patch < minor < major", () => {
    assert.equal(highestBump([]), "none");
    assert.equal(highestBump(["none", "patch"]), "patch");
    assert.equal(highestBump(["patch", "minor", "none"]), "minor");
    assert.equal(highestBump(["minor", "major", "patch"]), "major");
  });
});

describe("planRelease", () => {
  it("lets explicit .changes/ bump win, auto-patches changed digests without fragments, and leaves unchanged plugins untouched", () => {
    const currentManifests = new Map<string, PluginManifestSnapshot>([
      ["alpha", { name: "alpha", version: "1.2.0" }],
      ["beta", { name: "beta", version: "2.3.4" }],
      ["gamma", { name: "gamma", version: "0.5.0" }],
      ["delta", { name: "delta", version: "3.0.0" }],
    ]);

    const plan = planRelease({
      currentManifests,
      fragments: [
        {
          plugin: "alpha",
          path: ".changes/alpha/feat.md",
          bump: "minor",
          body: "### Added\n\n- Feature X.",
        },
        {
          plugin: "gamma",
          path: ".changes/gamma/chore.md",
          bump: "none",
          body: "### Changed\n\n- Internal refactor.",
        },
      ],
      digestDiffs: [
        {
          plugin: "alpha",
          status: "changed",
          changedFiles: ["lib/shared.sh"],
          changedCanonicals: ["lib/shared.sh"],
        },
        {
          plugin: "beta",
          status: "changed",
          changedFiles: ["lib/shared.sh", "lib/util.mjs"],
          changedCanonicals: ["lib/util.mjs", "lib/shared.sh"],
        },
      ],
    });

    assert.equal(plan.releases.length, 2);

    const alpha = plan.releases[0];
    assert.ok(alpha);
    assert.equal(alpha.plugin, "alpha");
    assert.equal(alpha.oldVersion, "1.2.0");
    assert.equal(alpha.newVersion, "1.3.0");
    assert.equal(alpha.bump, "minor");
    assert.equal(alpha.reason, "fragment-and-digest");
    assert.equal(alpha.autoChangelogEntry, null);
    assert.deepEqual(alpha.changedCanonicals, ["lib/shared.sh"]);

    const beta = plan.releases[1];
    assert.ok(beta);
    assert.equal(beta.plugin, "beta");
    assert.equal(beta.oldVersion, "2.3.4");
    assert.equal(beta.newVersion, "2.3.5");
    assert.equal(beta.bump, "patch");
    assert.equal(beta.reason, "auto-patch");
    assert.deepEqual(beta.changedCanonicals, ["lib/shared.sh", "lib/util.mjs"]);
    assert.match(beta.autoChangelogEntry ?? "", /`lib\/shared\.sh`, `lib\/util\.mjs`/u);

    assert.deepEqual(
      plan.noneOnly.map((item) => item.plugin),
      ["gamma"],
    );
    assert.deepEqual(plan.unchanged, ["delta"]);
  });

  it("auto-patches when only a bump: none fragment exists alongside a changed assembled digest", () => {
    const currentManifests = new Map<string, PluginManifestSnapshot>([
      ["alpha", { name: "alpha", version: "1.0.0" }],
    ]);
    const plan = planRelease({
      currentManifests,
      fragments: [
        {
          plugin: "alpha",
          path: ".changes/alpha/note.md",
          bump: "none",
          body: "### Changed\n\n- Docs tweak.",
        },
      ],
      digestDiffs: [
        {
          plugin: "alpha",
          status: "changed",
          changedFiles: ["scripts/helper.sh"],
          changedCanonicals: ["lib/helper.sh"],
        },
      ],
    });

    assert.equal(plan.releases.length, 1);
    assert.equal(plan.releases[0]?.newVersion, "1.0.1");
    assert.equal(plan.releases[0]?.reason, "auto-patch");
    assert.equal(plan.noneOnly.length, 0);
  });

  it("throws when a fragment references an unknown plugin", () => {
    assert.throws(
      () =>
        planRelease({
          currentManifests: new Map(),
          fragments: [
            {
              plugin: "ghost",
              path: ".changes/ghost/fix.md",
              bump: "patch",
              body: "fix",
            },
          ],
          digestDiffs: [],
        }),
      /references unknown plugin "ghost"/u,
    );
  });
});
