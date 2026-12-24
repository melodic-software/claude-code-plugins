import assert from "node:assert/strict";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { describe, test } from "node:test";

import { LIB_NAME, markerText } from "./common.mjs";
import { loadPlugin, readStamp, renderCopy, validateEntries } from "./install.mjs";
import { copyState, sourceAssets, sourceHash, sourceScript } from "./manifest.mjs";
import { nextId, plugin, repo, run, work } from "./test-helpers.mjs";

describe("manifest", () => {
  test("a rewriting pre-push entry and a bad event are rejected", () => {
    const errors = validateEntries({
      entries: [
        { name: "a", event: "pre-push", script: "a.sh", tools: [], rewrites: true },
        { name: "b", event: "post-merge", script: "b.sh", tools: [], rewrites: false },
      ],
    });
    assert.deepEqual(errors, [
      "entries[0]: a pre-push entry cannot rewrite",
      "entries[1].event must be one of pre-commit, pre-push, commit-msg",
    ]);
  });

  test("a plugin without entries.json is a usage error", () => {
    const root = plugin();
    rmSync(path.join(root, "git-hooks", "entries.json"));
    assert.equal(run(root, repo(), "verify").code, 2);
  });

  test("a plugin.json name that is not a bare plugin name is a usage error", () => {
    const root = plugin();
    writeFileSync(
      path.join(root, ".claude-plugin", "plugin.json"),
      JSON.stringify({ name: "../escape" }),
    );
    const r = run(root, repo(), "verify");
    assert.equal(r.code, 2);
    assert.match(r.err.join("\n"), /plugin name "\.\.\/escape" must match/);
  });

  for (const version of [null, "1.2.3"]) {
    test(`renderCopy -> readStamp -> copyState round-trip (${version ? `version ${version}` : "no version"})`, () => {
      const root = plugin();
      const meta = version ? { name: "demo-checks", version } : { name: "demo-checks" };
      writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify(meta));
      const loaded = loadPlugin(root);
      assert.equal(loaded.version, version);
      const entry = loaded.entries[0];
      const script = sourceScript(loaded, entry);
      const hash = sourceHash(loaded, entry);
      const rendered = renderCopy(loaded, entry, script);
      const stamp = readStamp(rendered);
      assert.deepEqual(stamp, {
        plugin: "demo-checks",
        name: entry.name,
        hash,
        version,
        body: script,
      });
      const dir = path.join(work, `installed-${nextId()}`);
      mkdirSync(dir, { recursive: true });
      const scriptFile = path.join(dir, entry.script);
      writeFileSync(path.join(dir, LIB_NAME), loaded.libText);
      for (const { name, text } of sourceAssets(loaded, entry))
        writeFileSync(path.join(dir, name), text);
      writeFileSync(scriptFile, rendered);
      assert.equal(copyState(scriptFile, entry, hash), "ok");
      assert.equal(copyState(scriptFile, entry, "0".repeat(64)), "stale");
      writeFileSync(scriptFile, `${rendered}# local edit\n`);
      assert.equal(copyState(scriptFile, entry, hash), "modified");
    });
  }

  test("readStamp rejects malformed or legacy inline-version stamps", () => {
    const hash = "a".repeat(64);
    assert.equal(readStamp("#!/bin/sh\necho hi\n"), null);
    assert.equal(
      readStamp(`#!/bin/sh\n# demo-checks word-check sha256:${hash} v1.2.3\necho hi\n`),
      null,
    );
  });

  test("unskippable accepts boolean and rejects non-boolean values; markerText marks unskippable entries", () => {
    assert.deepEqual(
      validateEntries({
        entries: [
          {
            name: "a",
            event: "pre-commit",
            script: "a.sh",
            tools: [],
            rewrites: false,
            unskippable: true,
          },
        ],
      }),
      [],
    );
    assert.deepEqual(
      validateEntries({
        entries: [
          {
            name: "a",
            event: "pre-commit",
            script: "a.sh",
            tools: [],
            rewrites: false,
            unskippable: "yes",
          },
        ],
      }),
      ["entries[0].unskippable must be true or false"],
    );
    assert.equal(
      markerText({ name: "guardrails" }, { script: "pre-commit-content.sh", unskippable: true }),
      "guardrails/pre-commit-content.sh\n# unskippable\n",
    );
    assert.equal(markerText({ name: "demo" }, { script: "word-check.sh" }), "demo/word-check.sh\n");
  });
});
