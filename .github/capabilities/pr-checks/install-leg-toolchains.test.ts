// test-scope: .github/capabilities/pr-checks/install-leg-toolchains.ts
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import {
  installLegToolchains,
  resolveLegNeeds,
  shouldMarkBrowserDownloaded,
} from "./install-leg-toolchains.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "install-leg-toolchains-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("resolveLegNeeds reads string value for leg and rejects missing leg", () => {
  assert.equal(resolveLegNeeds('{"0":"animation"}', "0"), "animation");
  assert.equal(resolveLegNeeds('{"0":"animation"}', "1"), null);
  assert.equal(resolveLegNeeds("not json", "0"), null);
});

test("shouldMarkBrowserDownloaded differentiates bash vs python lanes and respects cache hit", () => {
  assert.equal(shouldMarkBrowserDownloaded("bash", "browser", ""), true);
  assert.equal(shouldMarkBrowserDownloaded("bash", "animation", "false"), true);
  assert.equal(shouldMarkBrowserDownloaded("bash", "mediarender", "false"), true);
  assert.equal(shouldMarkBrowserDownloaded("bash", "mediarender", "true"), false);
  assert.equal(shouldMarkBrowserDownloaded("bash", "browser", "true"), false);
  assert.equal(shouldMarkBrowserDownloaded("python", "animation", ""), true);
  assert.equal(shouldMarkBrowserDownloaded("python", "browser", ""), false);
  assert.equal(shouldMarkBrowserDownloaded("python", "animation", "true"), false);
});

test("installLegToolchains runs setup script and emits browser_downloaded on cache miss", () => {
  withTempDir((dir) => {
    const setup = join(dir, "setup.sh");
    const argLog = join(dir, "arg");
    const outFile = join(dir, "out");
    writeFileSync(setup, `#!/usr/bin/env bash\nprintf '%s' "$1" >"${argLog}"\n`);
    chmodSync(setup, 0o755);
    writeFileSync(outFile, "");

    const rc = installLegToolchains({
      lane: "bash",
      leg: "0",
      legPlanJson: '{"0":"browser,lefthook"}',
      playwrightCacheHit: "false",
      githubOutput: outFile,
      setupScript: setup,
    });
    assert.equal(rc, 0);
    assert.equal(readFileSync(argLog, "utf8"), "browser,lefthook");
    assert.equal(readFileSync(outFile, "utf8"), "browser_downloaded=true\n");
  });
});

test("installLegToolchains fails closed when leg is absent from LEG_PLAN", () => {
  const logs: string[] = [];
  const rc = installLegToolchains({
    lane: "python",
    leg: "3",
    legPlanJson: '{"0":""}',
    log: (line) => logs.push(line),
  });
  assert.equal(rc, 1);
  assert.match(logs[0] ?? "", /^::error::the plan names no toolchains for leg 3/);
});
