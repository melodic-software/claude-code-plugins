// test-scope: .github/capabilities/pr-checks/run-bash-partition.ts .github/scripts/lib/step-runtime.mjs .github/package.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { chmodSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";

import {
  extractPartitionSuites,
  parseHybridSkipSuites,
  runBashPartition,
} from "./run-bash-partition.ts";

function withTempDir(fn: (dir: string) => void): void {
  const dir = mkdtempSync(join(tmpdir(), "run-bash-partition-test-"));
  try {
    fn(dir);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("extractPartitionSuites returns suites for partition or empty array on invalid/missing plan", () => {
  assert.deepEqual(
    extractPartitionSuites('{"guardrails":["a.test.sh","b.test.sh"]}', "guardrails"),
    ["a.test.sh", "b.test.sh"],
  );
  assert.deepEqual(extractPartitionSuites('{"guardrails":[]}', "guardrails"), []);
  assert.deepEqual(extractPartitionSuites("bad", "guardrails"), []);
});

test("parseHybridSkipSuites joins JSON array with colons and ignores malformed input", () => {
  assert.equal(parseHybridSkipSuites('["a.test.sh","b.test.sh"]'), "a.test.sh:b.test.sh");
  assert.equal(parseHybridSkipSuites("[]"), "");
  assert.equal(parseHybridSkipSuites("bad"), "");
});

test("runBashPartition writes partition-suites.txt, forwards hybrid skips, and invokes runner", () => {
  withTempDir((dir) => {
    const runner = join(dir, "run.sh");
    const logFile = join(dir, "args");
    const envFile = join(dir, "env");
    writeFileSync(
      runner,
      `#!/usr/bin/env bash\nprintf '%s' "$*" >"${logFile}"\nprintf '%s' "\${CI_SKIP_PYTHON_UNIT_SUITES:-}" >"${envFile}"\n`,
    );
    chmodSync(runner, 0o755);

    const rc = runBashPartition({
      partition: "source-control",
      planJson: '{"source-control":["scripts/a.test.sh","scripts/b.test.sh"]}',
      hybridSkipPyJson: '["scripts/b.test.sh"]',
      runnerTemp: dir,
      runnerScript: runner,
    });
    assert.equal(rc, 0);
    assert.equal(
      readFileSync(join(dir, "partition-suites.txt"), "utf8"),
      "scripts/a.test.sh\nscripts/b.test.sh\n",
    );
    assert.equal(
      readFileSync(logFile, "utf8"),
      `--jobs 3 --suites-from ${join(dir, "partition-suites.txt")}`,
    );
    assert.equal(readFileSync(envFile, "utf8"), "scripts/b.test.sh");
  });
});

test("runBashPartition fails closed when partition has no suites", () => {
  withTempDir((dir) => {
    const logs: string[] = [];
    const rc = runBashPartition({
      partition: "missing",
      planJson: '{"guardrails":["a.test.sh"]}',
      runnerTemp: dir,
      log: (line) => logs.push(line),
    });
    assert.equal(rc, 1);
    assert.match(logs[0] ?? "", /^::error::the plan gives partition missing no suites/);
  });
});

test("runBashPartition assembles plugin suites and sets USE_ASSEMBLED_PLUGINS=1 when opted in", () => {
  withTempDir((dir) => {
    const assembler = join(dir, "assemble.sh");
    const runner = join(dir, "run.sh");
    const assembleLog = join(dir, "assemble.log");
    const envLog = join(dir, "env.log");
    writeFileSync(assembler, `#!/usr/bin/env bash\nprintf '%s' "$*" >"${assembleLog}"\n`);
    writeFileSync(
      runner,
      `#!/usr/bin/env bash\nprintf '%s' "\${USE_ASSEMBLED_PLUGINS:-}" >"${envLog}"\n`,
    );
    chmodSync(assembler, 0o755);
    chmodSync(runner, 0o755);

    const rc = runBashPartition({
      partition: "guardrails",
      planJson: '{"guardrails":["plugins/guardrails/hooks/block.test.sh"]}',
      runnerTemp: dir,
      cwd: dir,
      assemblerScript: assembler,
      runnerScript: runner,
      useAssembledPlugins: "1",
    });
    assert.equal(rc, 0);
    assert.equal(
      readFileSync(assembleLog, "utf8"),
      `--from-suites ${join(dir, "partition-suites.txt")}`,
    );
    assert.equal(readFileSync(envLog, "utf8"), "1");

    const invalidLogs: string[] = [];
    const badRc = runBashPartition({
      partition: "guardrails",
      planJson: '{"guardrails":["plugins/guardrails/hooks/block.test.sh"]}',
      runnerTemp: dir,
      cwd: dir,
      useAssembledPlugins: "bogus",
      log: (line) => invalidLogs.push(line),
    });
    assert.equal(badRc, 2);
    assert.match(invalidLogs[0] ?? "", /invalid USE_ASSEMBLED_PLUGINS/u);
  });
});
