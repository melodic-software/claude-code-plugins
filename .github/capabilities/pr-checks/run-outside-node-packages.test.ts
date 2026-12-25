// test-scope: .github/capabilities/pr-checks/run-outside-node-packages.ts
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import { runOutsideNodePackages, selectOutsidePackages } from "./run-outside-node-packages.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "run-outside-node-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("selectOutsidePackages filters space-separated packages against non-comment list lines", () => {
  const list = "# comment\n.github/scripts/lib\nscripts/lane-transcripts\n\n";
  assert.deepEqual(selectOutsidePackages("plugins/miro/server .github/scripts/lib other", list), [
    ".github/scripts/lib",
  ]);
  assert.deepEqual(selectOutsidePackages("plugins/miro/server", list), []);
});

test("runOutsideNodePackages wraps suite execution with stop-commands token and resumes", () => {
  withTempDir((dir) => {
    writeFileSync(join(dir, "outside.txt"), ".github/scripts/lib\n");
    const runner = join(dir, "run.sh");
    writeFileSync(runner, "#!/usr/bin/env bash\nexit 0\n");
    chmodSync(runner, 0o755);

    let out = "";
    const rc = runOutsideNodePackages({
      packagesEnv: ".github/scripts/lib",
      runnerTemp: dir,
      packagesListPath: "outside.txt",
      runnerScript: runner,
      cwd: dir,
      tokenFactory: () => "deadbeef01234567",
      writeStdout: (chunk) => {
        out += chunk;
      },
    });
    assert.equal(rc, 0);
    assert.equal(
      readFileSync(join(dir, "outside-node-paths.txt"), "utf8"),
      ".github/scripts/lib\n",
    );
    assert.equal(out, "::stop-commands::deadbeef01234567\n::deadbeef01234567::\n");
  });
});

test("runOutsideNodePackages exits 0 without running when no packages match", () => {
  withTempDir((dir) => {
    writeFileSync(join(dir, "outside.txt"), ".github/scripts/lib\n");
    let out = "";
    const rc = runOutsideNodePackages({
      packagesEnv: "plugins/miro/server",
      runnerTemp: dir,
      packagesListPath: "outside.txt",
      cwd: dir,
      writeStdout: (chunk) => {
        out += chunk;
      },
    });
    assert.equal(rc, 0);
    assert.equal(out, "The plan names none of these packages.\n");
  });
});
