import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";

import { runRedReplay } from "./run-selection-audit.ts";

test("runRedReplay copies report.md to the run-scoped artifact path and preserves exit code", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "selection-replay-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const rc = runRedReplay("12345", temp, (_script, args) => {
    const outIdx = args.indexOf("--out");
    const outDir = args[outIdx + 1] ?? "";
    fs.mkdirSync(outDir, { recursive: true });
    fs.writeFileSync(path.join(outDir, "report.md"), "# Replay\n", "utf8");
    return 1;
  });
  assert.equal(rc, 1);
  assert.equal(
    fs.readFileSync(
      path.join(temp, "red-replay", "selection-red-replay-12345.md"),
      "utf8",
    ),
    "# Replay\n",
  );
});

test("runRedReplay succeeds cleanly when no report.md was produced", (t) => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(), "selection-replay-empty-"));
  t.after(() => fs.rmSync(temp, { recursive: true, force: true }));
  const rc = runRedReplay("999", temp, () => 0);
  assert.equal(rc, 0);
  assert.equal(
    fs.existsSync(
      path.join(temp, "red-replay", "selection-red-replay-999.md"),
    ),
    false,
  );
});
