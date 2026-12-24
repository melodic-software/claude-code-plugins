// test-scope: .github/capabilities/upstream-changelog/hash-scan-output.ts .github/capabilities/upstream-changelog/github-io.ts .github/workflows/_upstream-apply-changelog-scan.yml
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { hashScanOutput, main } from "./hash-scan-output.ts";

const sha256 = (text: string): string =>
  createHash("sha256").update(text).digest("hex");

test("hashScanOutput hashes plan.json", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-hash-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));

  writeFileSync(path.join(dir, "plan.json"), '{"release":"2.1.346"}\n');
  assert.deepEqual(hashScanOutput(dir), {
    plan: sha256('{"release":"2.1.346"}\n'),
  });
});

test("main writes the plan digest to GITHUB_OUTPUT", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-hash-main-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const ghOut = path.join(dir, "gh-out");
  writeFileSync(ghOut, "");
  writeFileSync(path.join(dir, "plan.json"), "{}\n");

  assert.equal(main({ OUT: dir, GITHUB_OUTPUT: ghOut }), 0);
  assert.equal(readFileSync(ghOut, "utf8"), `plan=${sha256("{}\n")}\n`);
});
