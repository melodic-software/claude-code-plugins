// test-scope: .github/capabilities/pr-checks/plan-test-lanes.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import { extractUnmapped, planTestLanes } from "./plan-test-lanes.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "plan-test-lanes-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("extractUnmapped reads unmapped count and defaults to 0", () => {
  assert.equal(extractUnmapped("bash=true\nunmapped=3\n"), "3");
  assert.equal(extractUnmapped("bash=true\n"), "0");
  assert.equal(extractUnmapped("unmapped=\n"), "0");
});

test("planTestLanes writes plan.txt, appends GITHUB_OUTPUT, and warns on unmapped files", () => {
  withTempDir((dir) => {
    const planner = join(dir, "planner.sh");
    writeFileSync(
      planner,
      "#!/usr/bin/env bash\necho \"args=$*\"\necho 'bash=true'\necho 'unmapped=2'\n",
    );
    chmodSync(planner, 0o755);
    const outFile = join(dir, "output");
    const summaryFile = join(dir, "summary");
    writeFileSync(outFile, "");
    writeFileSync(summaryFile, "");
    const logs: string[] = [];

    const res = planTestLanes({
      diffBase: "origin/main",
      runnerTemp: dir,
      githubOutput: outFile,
      githubStepSummary: summaryFile,
      plannerScript: planner,
      log: (line) => logs.push(line),
    });

    assert.equal(res.ok, true);
    assert.equal(res.unmapped, "2");
    assert.match(
      readFileSync(res.planPath, "utf8"),
      /args=--skip-covered-python-wrappers --base origin\/main/,
    );
    assert.equal(readFileSync(outFile, "utf8"), readFileSync(res.planPath, "utf8"));
    assert.equal(
      readFileSync(summaryFile, "utf8"),
      "affected-tests fallback: 2 unmapped file(s)\n",
    );
    assert.equal(logs.length, 1);
    assert.match(logs[0] ?? "", /^::warning::2 changed file\(s\) map to no suite/);
  });
});

test("planTestLanes reports error and returns ok=false when planner exits non-zero", () => {
  withTempDir((dir) => {
    const planner = join(dir, "fail.sh");
    writeFileSync(planner, "#!/usr/bin/env bash\nexit 2\n");
    chmodSync(planner, 0o755);
    const logs: string[] = [];
    const res = planTestLanes({
      runnerTemp: dir,
      plannerScript: planner,
      log: (line) => logs.push(line),
    });
    assert.equal(res.ok, false);
    assert.match(logs[0] ?? "", /^::error::scripts\/plan-test-lanes\.sh failed/);
  });
});
