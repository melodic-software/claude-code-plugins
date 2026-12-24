// test-scope: .github/capabilities/pr-checks/record-runner-tail.ts .github/scripts/lib/step-runtime.mjs
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { buildTailRows, formatStuckNotices, formatTailTable } from "./record-runner-tail.ts";

test("buildTailRows computes work/tail seconds, excludes CI Status, and detects cancelled-after-success", () => {
  const rows = buildTailRows([
    {
      name: "CI Status",
      started_at: "2026-01-01T00:00:00Z",
      completed_at: "2026-01-01T00:01:00Z",
      conclusion: "success",
      steps: [{ completed_at: "2026-01-01T00:00:50Z", conclusion: "success" }],
    },
    {
      name: "Lint Repo",
      started_at: "2026-01-01T00:00:00Z",
      completed_at: "2026-01-01T00:02:00Z",
      conclusion: "success",
      steps: [{ completed_at: "2026-01-01T00:01:45Z", conclusion: "success" }],
    },
    {
      name: "Test Bash",
      started_at: "2026-01-01T00:00:00Z",
      completed_at: "2026-01-01T00:05:00Z",
      conclusion: "cancelled",
      steps: [
        { completed_at: "2026-01-01T00:03:00Z", conclusion: "success" },
        { completed_at: "2026-01-01T00:03:00Z", conclusion: "skipped" },
      ],
    },
  ]);

  assert.deepEqual(rows, [
    { name: "Lint Repo", workSeconds: 105, tailSeconds: 15, outcome: "success" },
    { name: "Test Bash", workSeconds: 180, tailSeconds: 120, outcome: "cancelled-after-success" },
  ]);

  const table = formatTailTable(rows);
  assert.match(table, /\| Lint Repo \| 105 \| 15 \| success \|/);
  assert.match(table, /\| Test Bash \| 180 \| 120 \| cancelled-after-success \|/);

  assert.deepEqual(formatStuckNotices(rows), [
    "::notice title=cancelled-after-success::job=TestBash tail_s=120",
  ]);
});

test("the script warns once and still writes the empty table when the jobs read fails", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "record-runner-tail-test-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  for (const [name, body] of [
    ["failed command", "return 1"],
    ["bad JSON", "echo not-json"],
    ["bad payload", "echo '{\"jobs\": 5}'"],
  ]) {
    const summary = join(dir, "summary.md");
    writeFileSync(join(dir, "gh-read.sh"), `gh_read() { ${body}; }\n`);
    writeFileSync(summary, "");
    const script = fileURLToPath(new URL("./record-runner-tail.ts", import.meta.url));
    const run = spawnSync(process.execPath, [script], {
      encoding: "utf8",
      env: { ...process.env, RUNNER_TEMP: dir, GITHUB_STEP_SUMMARY: summary },
    });
    assert.equal(run.status, 0, name);
    assert.equal(run.stdout, "", name);
    assert.equal(
      run.stderr.split("::warning::Could not read this attempt's jobs; no runner tails recorded.\n")
        .length,
      2,
      name,
    );
    assert.equal(readFileSync(summary, "utf8"), formatTailTable([]), name);
  }
});
