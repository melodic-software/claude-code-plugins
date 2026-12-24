import assert from "node:assert/strict";
import { mkdirSync, rmSync, statSync, utimesSync, writeFileSync } from "node:fs";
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
    writeFileSync(path.join(root, ".claude-plugin", "plugin.json"), JSON.stringify({ name: "../escape" }));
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
      for (const { name, text } of sourceAssets(loaded, entry)) writeFileSync(path.join(dir, name), text);
      writeFileSync(scriptFile, rendered);
      assert.equal(copyState(scriptFile, entry, hash), "ok");
      assert.equal(copyState(scriptFile, entry, "0".repeat(64)), "stale");
      writeFileSync(scriptFile, `${rendered}# local edit\n`);
      assert.equal(copyState(scriptFile, entry, hash), "modified");
    });
  }

  test("upgrade: an unedited copy of an entry that grows from 13 to 16 assets already on disk is stale, not modified", () => {
    const names = Array.from({ length: 16 }, (_, i) => `asset-${i}.awk`);
    const gained = names.slice(5, 8);
    const entry = { name: "word-check", event: "pre-commit", script: "word-check.sh", tools: ["grep"], rewrites: false };
    const listing = (kept) => ({ ...entry, assets: kept.map((n) => `config/${n}`) });
    const root = plugin([listing(names.filter((n) => !gained.includes(n)))]);
    mkdirSync(path.join(root, "config"));
    for (const name of names) writeFileSync(path.join(root, "config", name), `# ${name}\n`);
    const dir = repo();
    assert.equal(run(root, dir, "copy", "--scope", "local").code, 0);
    writeFileSync(path.join(root, "git-hooks", "entries.json"), JSON.stringify({ entries: [listing(names)] }));
    const hooks = path.join(dir, ".git", "hooks", "demo-checks");
    const installedAt = statSync(path.join(hooks, entry.script)).mtimeMs;
    const place = (name, offsetMs) => {
      const at = new Date(installedAt + offsetMs);
      writeFileSync(path.join(hooks, name), `# ${name}\n`);
      utimesSync(path.join(hooks, name), at, at);
    };
    for (const name of gained) place(name, -60_000);
    assert.match(run(root, dir, "verify").out[0], /^stale\tword-check\t/);
    place(gained[0], 60_000);
    assert.match(run(root, dir, "verify").out[0], /^modified\tword-check\t/, "a gained asset written after the install");
    place(gained[0], -60_000);
    assert.equal(run(root, dir, "copy", "--scope", "local").json()[0].status, "refreshed");
    assert.equal(run(root, dir, "verify").out[0], "ok\tword-check");
  });

  test("readStamp rejects malformed or legacy inline-version stamps", () => {
    const hash = "a".repeat(64);
    assert.equal(readStamp("#!/bin/sh\necho hi\n"), null);
    assert.equal(readStamp(`#!/bin/sh\n# demo-checks word-check sha256:${hash} v1.2.3\necho hi\n`), null);
  });

  test("unskippable accepts boolean and rejects non-boolean values; markerText marks unskippable entries", () => {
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
    assert.equal(markerText({ name: "guardrails" }, { script: "pre-commit-content.sh", unskippable: true }), "guardrails/pre-commit-content.sh\n# unskippable\n");
    assert.equal(markerText({ name: "demo" }, { script: "word-check.sh" }), "demo/word-check.sh\n");
  });
});

