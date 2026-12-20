import assert from "node:assert/strict";
import {
  rmSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { describe, test } from "node:test";
import { validateEntries } from "./install.mjs";
import {
  plugin,
  repo,
  run,
} from "./test-helpers.mjs";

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
    writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "../escape" }));
    const r = run(root, repo(), "verify");
    assert.equal(r.code, 2);
    assert.match(r.err.join("\n"), /plugin name "\.\.\/escape" must match/);
  });

  test("unskippable accepts booleans and rejects non-booleans", () => {
    assert.deepEqual(
      validateEntries({
        entries: [{ name: "a", event: "pre-commit", script: "a.sh", tools: [], rewrites: false, unskippable: true }],
      }),
      [],
    );
    assert.deepEqual(
      validateEntries({
        entries: [{ name: "a", event: "pre-commit", script: "a.sh", tools: [], rewrites: false, unskippable: "yes" }],
      }),
      ["entries[0].unskippable must be true or false"],
    );
  });
});

