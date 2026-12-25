// test-scope: .github/capabilities/pr-checks/install-partition-toolchains.ts .github/capabilities/pr-checks/resolve-partition-flags.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import {
  installPartitionToolchains,
  resolvePartitionNeeds,
  shouldMarkBrowserDownloaded,
} from "./install-partition-toolchains.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "install-partition-toolchains-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("resolvePartitionNeeds reads string value for partition and rejects missing partition", () => {
  assert.equal(
    resolvePartitionNeeds('{"media-and-video":"animation"}', "media-and-video"),
    "animation",
  );
  assert.equal(resolvePartitionNeeds('{"media-and-video":"animation"}', "guardrails"), null);
  assert.equal(resolvePartitionNeeds("not json", "guardrails"), null);
});

test("shouldMarkBrowserDownloaded differentiates bash vs python lanes and respects cache hit", () => {
  assert.equal(shouldMarkBrowserDownloaded("bash", "browser", ""), true);
  assert.equal(shouldMarkBrowserDownloaded("bash", "animation", "false"), true);
  assert.equal(shouldMarkBrowserDownloaded("bash", "mediarender", "false"), true);
  assert.equal(shouldMarkBrowserDownloaded("bash", "mediarender", "true"), false);
  assert.equal(shouldMarkBrowserDownloaded("bash", "browser", "true"), false);
  assert.equal(shouldMarkBrowserDownloaded("python", "animation", ""), true);
  assert.equal(shouldMarkBrowserDownloaded("python", "mediarender", ""), true);
  assert.equal(shouldMarkBrowserDownloaded("python", "mediarender", "true"), false);
  assert.equal(shouldMarkBrowserDownloaded("python", "browser", ""), false);
  assert.equal(shouldMarkBrowserDownloaded("python", "animation", "true"), false);
});

test("installPartitionToolchains runs setup script and emits browser_downloaded on cache miss", () => {
  withTempDir((dir) => {
    const setup = join(dir, "setup.sh");
    const argLog = join(dir, "arg");
    const outFile = join(dir, "out");
    writeFileSync(setup, `#!/usr/bin/env bash\nprintf '%s' "$1" >"${argLog}"\n`);
    chmodSync(setup, 0o755);
    writeFileSync(outFile, "");

    const rc = installPartitionToolchains({
      lane: "bash",
      partition: "planning-browser",
      partitionNeedsJson: '{"planning-browser":"browser,lefthook"}',
      playwrightCacheHit: "false",
      githubOutput: outFile,
      setupScript: setup,
    });
    assert.equal(rc, 0);
    assert.equal(readFileSync(argLog, "utf8"), "browser,lefthook");
    assert.equal(readFileSync(outFile, "utf8"), "browser_downloaded=true\n");
  });
});

test("installPartitionToolchains fails closed when partition is absent from PARTITION_NEEDS", () => {
  const logs: string[] = [];
  const rc = installPartitionToolchains({
    lane: "python",
    partition: "missing-part",
    partitionNeedsJson: '{"planning":""}',
    log: (line) => logs.push(line),
  });
  assert.equal(rc, 1);
  assert.match(logs[0] ?? "", /^::error::the plan names no toolchains for partition missing-part/);
});
