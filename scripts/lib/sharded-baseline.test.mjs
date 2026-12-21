import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

import {
  guardLegacyFlatBaseline,
  isSingleFileMode,
  loadShardedBaseline,
  shardNameForPath,
  writeShardedBaseline,
} from "./sharded-baseline.mjs";

function parseCountRow(row) {
  const match = /^(\S+)\s+([1-9][0-9]*)$/.exec(row);
  if (!match) return null;
  return { key: match[1], path: match[1], value: Number(match[2]) };
}

function formatRows(header, entries) {
  const rows = [...entries.entries()]
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
    .map(([k, v]) => `${k} ${v}`);
  return header + (rows.length > 0 ? `${rows.join("\n")}\n` : "");
}

test("shardNameForPath maps plugin paths to plugin name and others to _global", () => {
  assert.equal(shardNameForPath("plugins/alpha/skills/x/SKILL.md"), "alpha");
  assert.equal(shardNameForPath("plugins/harness-ops/agents/a.md"), "harness-ops");
  assert.equal(shardNameForPath("docs/guide.md"), "_global");
  assert.equal(shardNameForPath("plugins/"), "_global");
});

test("isSingleFileMode distinguishes files and suffixes from directories", () => {
  const dir = mkdtempSync(join(tmpdir(), "sharded-baseline-"));
  try {
    const filePath = join(dir, "flat.txt");
    writeFileSync(filePath, "a 1\n", "utf8");
    const subDir = join(dir, "shards");
    mkdirSync(subDir);
    assert.equal(isSingleFileMode(filePath), true);
    assert.equal(isSingleFileMode(join(dir, "future.txt")), true);
    assert.equal(isSingleFileMode(subDir), false);
    assert.equal(isSingleFileMode(join(dir, "future-dir")), false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("writeShardedBaseline and loadShardedBaseline round-trip and prune cleanly", () => {
  const dir = mkdtempSync(join(tmpdir(), "sharded-baseline-"));
  try {
    const baseDir = join(dir, "baselines");
    const entries = new Map([
      ["plugins/alpha/skills/a/SKILL.md", 2],
      ["plugins/beta/skills/b/SKILL.md", 5],
      ["docs/root.md", 1],
    ]);
    const shardCount = writeShardedBaseline(baseDir, entries, {
      keyPath: (k) => k,
      formatSingle: (m) => formatRows("# single\n", m),
      formatShard: (s, m) => formatRows(`# shard ${s}\n`, m),
    });
    assert.equal(shardCount, 3);

    const loaded = loadShardedBaseline(baseDir, {
      root: dir,
      parseRow: parseCountRow,
    });
    assert.deepEqual(loaded.errors, []);
    assert.deepEqual(loaded.emptyFiles, []);
    assert.deepEqual(loaded.entries, entries);

    const betaBefore = readFileSync(join(baseDir, "beta.txt"), "utf8");
    entries.delete("plugins/alpha/skills/a/SKILL.md");
    const afterCount = writeShardedBaseline(baseDir, entries, {
      keyPath: (k) => k,
      formatSingle: (m) => formatRows("# single\n", m),
      formatShard: (s, m) => formatRows(`# shard ${s}\n`, m),
    });
    assert.equal(afterCount, 2);
    assert.equal(readFileSync(join(baseDir, "beta.txt"), "utf8"), betaBefore);
    const reloaded = loadShardedBaseline(baseDir, {
      root: dir,
      parseRow: parseCountRow,
    });
    assert.equal(reloaded.entries.has("plugins/alpha/skills/a/SKILL.md"), false);
    assert.equal(reloaded.entries.get("plugins/beta/skills/b/SKILL.md"), 5);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("loadShardedBaseline catches misplaced rows, malformed rows, duplicates, and empty shards", () => {
  const dir = mkdtempSync(join(tmpdir(), "sharded-baseline-"));
  try {
    const baseDir = join(dir, "baselines");
    mkdirSync(baseDir);
    writeFileSync(join(baseDir, "empty.txt"), "# comment\n", "utf8");
    writeFileSync(
      join(baseDir, "wrong.txt"),
      "plugins/alpha/skills/a/SKILL.md 2\nnot-a-row\n",
      "utf8",
    );
    writeFileSync(
      join(baseDir, "beta.txt"),
      "plugins/beta/skills/b/SKILL.md 1\nplugins/beta/skills/b/SKILL.md 3\n",
      "utf8",
    );

    const loaded = loadShardedBaseline(baseDir, {
      root: dir,
      parseRow: parseCountRow,
    });
    assert.equal(loaded.emptyFiles.length, 1);
    assert.match(loaded.emptyFiles[0], /empty\.txt$/);
    assert.ok(loaded.errors.some((e) => e.includes("alpha.txt")));
    assert.ok(loaded.errors.some((e) => e.includes("malformed row")));
    assert.ok(loaded.errors.some((e) => e.includes("duplicate row")));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("guardLegacyFlatBaseline reports error only when legacy file exists without env override", () => {
  const dir = mkdtempSync(join(tmpdir(), "sharded-baseline-"));
  try {
    assert.equal(
      guardLegacyFlatBaseline(dir, "scripts/old.txt", "scripts/new", undefined),
      null,
    );
    mkdirSync(join(dir, "scripts"), { recursive: true });
    writeFileSync(join(dir, "scripts/old.txt"), "", "utf8");
    assert.equal(
      guardLegacyFlatBaseline(dir, "scripts/old.txt", "scripts/new", "custom.txt"),
      null,
    );
    const err = guardLegacyFlatBaseline(dir, "scripts/old.txt", "scripts/new", undefined);
    assert.ok(err?.includes("scripts/old.txt"));
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
