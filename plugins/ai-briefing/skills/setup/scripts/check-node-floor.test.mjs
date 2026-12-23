#!/usr/bin/env node

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

import { checkNodeFloor } from "./check-node-floor.mjs";

const SELF_DIR = dirname(fileURLToPath(import.meta.url));
const CLI = join(SELF_DIR, "check-node-floor.mjs");
const BUILD_PKG = join(SELF_DIR, "../../generate/output/build/package.json");

test("accepts the floor major and every later major", () => {
  for (const v of ["24.0.0", "24.11.1", "25.2.0", "26.1.0", "27.0.0", "30.4.5"]) {
    assert.deepEqual(checkNodeFloor(">=24", v), { ok: true, floor: "24" }, v);
  }
});

test("rejects majors below the floor with a message naming the floor", () => {
  const r = checkNodeFloor(">=24", "22.12.0");
  assert.equal(r.ok, false);
  assert.match(r.message, /requires Node\.js >=24/);
  assert.match(r.message, /22\.12\.0/);
});

test("compares minor and patch when the floor names them", () => {
  assert.equal(checkNodeFloor(">=24.3", "24.2.9").ok, false);
  assert.equal(checkNodeFloor(">=24.3", "24.3.0").ok, true);
  assert.equal(checkNodeFloor(">= 24.3.1", "24.3.0").ok, false);
  assert.equal(checkNodeFloor(">= 24.3.1", "25.0.0").ok, true);
});

test("fails closed on a range it cannot read as a single floor", () => {
  for (const range of [undefined, "", "^24", "24 || 26", ">=24 <27", "latest"]) {
    const r = checkNodeFloor(range, "26.0.0");
    assert.equal(r.ok, false, String(range));
    assert.match(r.message, /engines\.node/);
  }
});

test("CLI exits 0 when the running Node meets the manifest's floor", () => {
  const dir = mkdtempSync(join(tmpdir(), "node-floor-"));
  try {
    const pkg = join(dir, "package.json");
    writeFileSync(pkg, JSON.stringify({ engines: { node: ">=1" } }));
    const r = spawnSync(process.execPath, [CLI, pkg], { encoding: "utf8" });
    assert.equal(r.status, 0, r.stderr);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("CLI evaluates the running Node against the build package's engines", () => {
  const range = JSON.parse(readFileSync(BUILD_PKG, "utf8")).engines?.node;
  assert.equal(checkNodeFloor(range, "999.0.0").ok, true, String(range));
  const expected = checkNodeFloor(range, process.versions.node);
  const r = spawnSync(process.execPath, [CLI, BUILD_PKG], { encoding: "utf8" });
  if (expected.ok) {
    assert.equal(r.status, 0, r.stderr);
  } else {
    assert.equal(r.status, 1, r.stderr);
    assert.match(r.stderr, /requires Node\.js >=/);
  }
});

test("CLI exits 1 naming the floor when the running Node is below it", () => {
  const dir = mkdtempSync(join(tmpdir(), "node-floor-"));
  try {
    const pkg = join(dir, "package.json");
    writeFileSync(pkg, JSON.stringify({ engines: { node: ">=999" } }));
    const r = spawnSync(process.execPath, [CLI, pkg], { encoding: "utf8" });
    assert.equal(r.status, 1);
    assert.match(r.stderr, /requires Node\.js >=999/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("CLI exits 1 when the manifest is missing", () => {
  const r = spawnSync(process.execPath, [CLI, join(SELF_DIR, "no-such-package.json")], {
    encoding: "utf8",
  });
  assert.equal(r.status, 1);
  assert.match(r.stderr, /cannot read/);
});
