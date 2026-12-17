// test-scope: .github/capabilities/pr-checks/record-runner-tail.ts
import assert from "node:assert/strict";
import { test } from "node:test";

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
