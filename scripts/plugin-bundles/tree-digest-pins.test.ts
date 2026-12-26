// test-scope: scripts/plugin-bundles/tree-digest.ts
import assert from "node:assert/strict";
import { describe, it } from "node:test";

import type { PluginTreeDigest } from "./tree-digest.ts";
import { computePluginTreeDigest, diffPluginDigests } from "./tree-digest.ts";

function digestOf(plugin: string, script: string): PluginTreeDigest {
  const content = (text: string): Uint8Array => new TextEncoder().encode(text);
  return computePluginTreeDigest(plugin, [
    { relPath: "scripts/run.sh", executable: true, content: content(script) },
    {
      relPath: ".claude-plugin/plugin.json",
      executable: false,
      content: content('{"version":"1.0.0","name":"x","author":{"url":"u","name":"n"}}'),
    },
  ]);
}

describe("plugin digest values", () => {
  it("keeps the byte framing of the tree digest and the file digests", () => {
    const digest = digestOf("alpha", "echo ok\n");
    assert.deepEqual(
      [digest.sha256, ...digest.fileDigests],
      [
        "dc9054094558eb49a310523563c559076a7bbb7502a20a862c12a9b51f0e6584",
        [
          ".claude-plugin/plugin.json",
          "af89389e3cfcb60e4d77033a93c571b14a38c3a9e29fe36ec7cd57fb5016a1f5",
        ],
        ["scripts/run.sh", "42edc2f608174af9498c7061aae885e9d378983c50a95ccb12cf8438efb50c15"],
      ],
    );
  });

  it("reports the digest of each side, and null for a missing side", () => {
    const one = digestOf("alpha", "one\n");
    const two = digestOf("alpha", "two\n");
    const prior = new Map([
      ["changed", one],
      ["removed", one],
    ]);
    const current = new Map([
      ["added", two],
      ["changed", two],
    ]);
    const files = [".claude-plugin/plugin.json", "scripts/run.sh"];
    assert.deepEqual(diffPluginDigests(current, prior), [
      {
        plugin: "added",
        status: "added",
        priorDigest: null,
        currentDigest: two.sha256,
        changedFiles: files,
        changedCanonicals: [],
      },
      {
        plugin: "changed",
        status: "changed",
        priorDigest: one.sha256,
        currentDigest: two.sha256,
        changedFiles: ["scripts/run.sh"],
        changedCanonicals: [],
      },
      {
        plugin: "removed",
        status: "removed",
        priorDigest: one.sha256,
        currentDigest: null,
        changedFiles: files,
        changedCanonicals: [],
      },
    ]);
  });
});
