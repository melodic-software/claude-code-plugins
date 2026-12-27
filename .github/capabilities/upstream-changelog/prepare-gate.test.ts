// test-scope: .github/capabilities/upstream-changelog/prepare-gate.ts .github/scripts/lib/step-runtime.mjs .github/workflows/_upstream-apply-changelog-select.yml
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { test } from "node:test";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";
import { prepareGate, resolveDailyCap } from "./prepare-gate.ts";

test("resolveDailyCap reads configured daily-cap and falls back to 3", () => {
  assert.equal(
    resolveDailyCap(JSON.stringify({ lanes: { "upstream-apply-changelog": { "daily-cap": 5 } } })),
    5,
  );
  assert.equal(resolveDailyCap(JSON.stringify({ lanes: {} })), 3);
  assert.equal(
    resolveDailyCap(
      JSON.stringify({ lanes: { "upstream-apply-changelog": { "daily-cap": "x" } } }),
    ),
    3,
  );
  assert.equal(
    resolveDailyCap(JSON.stringify({ lanes: { "upstream-apply-changelog": { "daily-cap": 0 } } })),
    3,
  );
});

test("prepareGate writes changelog status on schedule and exports DAILY_CAP to GITHUB_ENV", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-gate-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const envFile = path.join(dir, "gh-env");
  const statusFile = path.join(dir, "status.txt");
  writeFileSync(envFile, "");

  const cap = prepareGate(
    { EVENT_NAME: "schedule", STATUS_FILE: statusFile, GITHUB_ENV: envFile },
    {
      runChangelogStatus: () => "PENDING 2.1.341\n",
      readLanesConfig: () =>
        JSON.stringify({ lanes: { "upstream-apply-changelog": { "daily-cap": 4 } } }),
    },
  );
  assert.equal(cap, 4);
  assert.equal(readFileSync(statusFile, "utf8"), "PENDING 2.1.341\n");
  assert.equal(readFileSync(envFile, "utf8"), "DAILY_CAP=4\n");
});

test("prepareGate skips changelog-status on workflow_dispatch", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-gate-disp-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const envFile = path.join(dir, "gh-env");
  writeFileSync(envFile, "");
  let called = false;

  const cap = prepareGate(
    { EVENT_NAME: "workflow_dispatch", GITHUB_ENV: envFile },
    {
      runChangelogStatus: () => {
        called = true;
        return "";
      },
      readLanesConfig: () => JSON.stringify({ lanes: {} }),
    },
  );
  assert.equal(called, false);
  assert.equal(cap, 3);
  assert.equal(readFileSync(envFile, "utf8"), "DAILY_CAP=3\n");
});

test("setOutputs with singleLine rejects multiline values and invalid key names", (t) => {
  const dir = mkdtempSync(path.join(tmpdir(), "uac-io-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const outFile = path.join(dir, "gh-out");
  writeFileSync(outFile, "");

  assert.throws(
    () => setOutputs({ DAILY_CAP: "3\nINJECTED=1" }, outFile, { singleLine: true }),
    /Multiline value/,
  );
  assert.throws(
    () => setOutputs({ DAILY_CAP: "3\rINJECTED=1" }, outFile, { singleLine: true }),
    /Multiline value/,
  );
  assert.throws(
    () => setOutputs({ "BAD KEY": "1" }, outFile, { singleLine: true }),
    /Invalid GitHub output key/,
  );
  assert.equal(readFileSync(outFile, "utf8"), "");
});
