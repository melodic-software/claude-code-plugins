// test-scope: .github/capabilities/pr-checks/run-bash-leg.ts
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import { extractLegSuites, runBashLeg } from "./run-bash-leg.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "run-bash-leg-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("extractLegSuites returns suites for leg or empty array on invalid/missing plan", () => {
  assert.deepEqual(extractLegSuites('{"0":["a.test.sh","b.test.sh"]}', "0"), [
    "a.test.sh",
    "b.test.sh",
  ]);
  assert.deepEqual(extractLegSuites('{"0":[]}', "0"), []);
  assert.deepEqual(extractLegSuites("bad", "0"), []);
});

test("runBashLeg writes leg-suites.txt and invokes runner script", () => {
  withTempDir((dir) => {
    const runner = join(dir, "run.sh");
    const logFile = join(dir, "args");
    writeFileSync(runner, `#!/usr/bin/env bash\nprintf '%s' "$*" >"${logFile}"\n`);
    chmodSync(runner, 0o755);

    const rc = runBashLeg({
      leg: "1",
      planJson: '{"1":["scripts/a.test.sh","scripts/b.test.sh"]}',
      runnerTemp: dir,
      runnerScript: runner,
    });
    assert.equal(rc, 0);
    assert.equal(
      readFileSync(join(dir, "leg-suites.txt"), "utf8"),
      "scripts/a.test.sh\nscripts/b.test.sh\n",
    );
    assert.equal(
      readFileSync(logFile, "utf8"),
      `--jobs 3 --suites-from ${join(dir, "leg-suites.txt")}`,
    );
  });
});

test("runBashLeg fails closed when leg has no suites", () => {
  withTempDir((dir) => {
    const logs: string[] = [];
    const rc = runBashLeg({
      leg: "2",
      planJson: '{"0":["a.test.sh"]}',
      runnerTemp: dir,
      log: (line) => logs.push(line),
    });
    assert.equal(rc, 1);
    assert.match(logs[0] ?? "", /^::error::the plan gives leg 2 no suites/);
  });
});
