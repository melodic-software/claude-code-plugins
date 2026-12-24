import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import process from "node:process";
import test from "node:test";
import { checker, runCheckerOn } from "./security-binding-test-helpers.mjs";

test("a JSON null document is refused like any other non-object root", () => {
  const dir = mkdtempSync(join(tmpdir(), "security-binding-"));
  try {
    const file = join(dir, "binding.json");
    writeFileSync(file, "null\n");
    const result = spawnSync(process.execPath, [checker, file], { encoding: "utf8" });
    assert.equal(result.status, 1, result.stdout);
    assert.match(result.stderr, /binding: document root must be an object/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a promotion entry must state promoted or unpromoted", () => {
  const entry = {
    ratified_by_change: "change/1",
    evidence_window: "2026-06-01..2026-06-28",
    ratified_at: "2026-06-30T00:00:00Z",
  };
  const run = (value) =>
    runCheckerOn("valid.json", (binding) => {
      binding.promotion_state = { "C2-auto-merge": value };
    });
  for (const value of [{}, entry]) {
    const result = run(value);
    assert.equal(result.status, 1, result.stdout);
    assert.match(result.stderr, /promotion_state\.C2-auto-merge\.state: undefined is not one of promoted \| unpromoted/);
  }
  const unpromoted = run({ state: "unpromoted", ...entry });
  assert.equal(unpromoted.status, 0, unpromoted.stderr);
});
