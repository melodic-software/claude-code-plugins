// test-scope: scripts/plugin-bundles/tree-digest.ts scripts/plugin-bundles/bundle-manifest.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { parseBundleManifest } from "./bundle-manifest.ts";
import type { PluginTreeDigest, TreeFileInput } from "./tree-digest.ts";
import { computePluginTreeDigest, diffPluginDigests } from "./tree-digest.ts";

const enc = (text: string): Uint8Array => new TextEncoder().encode(text);

function file(relPath: string, text: string, executable = false): TreeFileInput {
  return { relPath, executable, content: enc(text) };
}

describe("computePluginTreeDigest", () => {
  it("is deterministic regardless of input file order and ignores plugin.json#version and CHANGELOG.md", () => {
    const v1Files = [
      file("scripts/run.sh", "#!/usr/bin/env bash\necho ok\n", true),
      file(".claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0","description":"desc"}'),
      file("CHANGELOG.md", "## [1.0.0]\n- Initial\n"),
    ];
    const v2Files = [
      file("CHANGELOG.md", "## [1.0.1]\n- Updated changelog\n\n## [1.0.0]\n- Initial\n"),
      file(
        ".claude-plugin/plugin.json",
        '{\n  "description": "desc",\n  "version": "9.9.9",\n  "name": "alpha"\n}',
      ),
      file("scripts/run.sh", "#!/usr/bin/env bash\necho ok\n", true),
    ];

    const d1 = computePluginTreeDigest("alpha", v1Files);
    const d2 = computePluginTreeDigest("alpha", v2Files);
    assert.equal(d1.sha256, d2.sha256);
    assert.equal(d1.fileDigests.has("CHANGELOG.md"), false);
  });

  it("changes digest when file bytes, executable bit, or non-version manifest metadata changes", () => {
    const base = computePluginTreeDigest("alpha", [
      file(".claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0","description":"old"}'),
      file("scripts/run.sh", "echo ok\n", false),
    ]);
    const execChanged = computePluginTreeDigest("alpha", [
      file(".claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0","description":"old"}'),
      file("scripts/run.sh", "echo ok\n", true),
    ]);
    const descChanged = computePluginTreeDigest("alpha", [
      file(".claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0","description":"new"}'),
      file("scripts/run.sh", "echo ok\n", false),
    ]);

    assert.notEqual(base.sha256, execChanged.sha256);
    assert.notEqual(base.sha256, descChanged.sha256);
  });

  it("rejects duplicate relative paths", () => {
    assert.throws(
      () =>
        computePluginTreeDigest("alpha", [
          file("scripts/a.sh", "one"),
          file("scripts/a.sh", "two"),
        ]),
      /Duplicate relative path/u,
    );
  });
});

describe("diffPluginDigests", () => {
  it("detects added, changed (with causal canonicals), removed, and skips unchanged plugins", () => {
    const manifest = parseBundleManifest(
      [
        "lib/shared.sh plugins/alpha/lib/shared.sh",
        "lib/other.mjs plugins/alpha/lib/other.mjs",
        "lib/shared.sh plugins/delta/lib/shared.sh",
      ].join("\n"),
    );

    const alphaPrior = computePluginTreeDigest("alpha", [
      file(".claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0"}'),
      file("lib/shared.sh", "v1", true),
      file("lib/other.mjs", "same"),
    ]);
    const alphaCurrent = computePluginTreeDigest("alpha", [
      file(".claude-plugin/plugin.json", '{"name":"alpha","version":"1.0.0"}'),
      file("lib/shared.sh", "v2", true),
      file("lib/other.mjs", "same"),
    ]);

    const betaUnchanged = computePluginTreeDigest("beta", [
      file(".claude-plugin/plugin.json", '{"name":"beta","version":"2.0.0"}'),
    ]);

    const gammaRemoved = computePluginTreeDigest("gamma", [
      file(".claude-plugin/plugin.json", '{"name":"gamma","version":"0.1.0"}'),
    ]);

    const deltaAdded = computePluginTreeDigest("delta", [
      file(".claude-plugin/plugin.json", '{"name":"delta","version":"0.1.0"}'),
      file("lib/shared.sh", "v2", true),
    ]);

    const prior = new Map<string, PluginTreeDigest>([
      ["alpha", alphaPrior],
      ["beta", betaUnchanged],
      ["gamma", gammaRemoved],
    ]);
    const current = new Map<string, PluginTreeDigest>([
      ["alpha", alphaCurrent],
      ["beta", betaUnchanged],
      ["delta", deltaAdded],
    ]);

    const diffs = diffPluginDigests(current, prior, manifest);
    assert.deepEqual(
      diffs.map((d) => ({
        plugin: d.plugin,
        status: d.status,
        priorDigest: d.priorDigest,
        currentDigest: d.currentDigest,
        changedFiles: d.changedFiles,
        changedCanonicals: d.changedCanonicals,
      })),
      [
        {
          plugin: "alpha",
          status: "changed",
          priorDigest: alphaPrior.sha256,
          currentDigest: alphaCurrent.sha256,
          changedFiles: ["lib/shared.sh"],
          changedCanonicals: ["lib/shared.sh"],
        },
        {
          plugin: "delta",
          status: "added",
          priorDigest: null,
          currentDigest: deltaAdded.sha256,
          changedFiles: [".claude-plugin/plugin.json", "lib/shared.sh"],
          changedCanonicals: ["lib/shared.sh"],
        },
        {
          plugin: "gamma",
          status: "removed",
          priorDigest: gammaRemoved.sha256,
          currentDigest: null,
          changedFiles: [".claude-plugin/plugin.json"],
          changedCanonicals: [],
        },
      ],
    );
  });
});
