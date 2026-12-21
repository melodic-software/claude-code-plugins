import assert from "node:assert/strict";
import { test } from "node:test";

import { resolveTriageHandoff } from "./validate-handoff.ts";

test("resolveTriageHandoff accepts matching workflow_run handoff and rejects wrong label or non-numeric issue", () => {
  assert.deepEqual(
    resolveTriageHandoff({
      EVENT_NAME: "workflow_run",
      EXPECTED_LABELS: "needs-exploration,needs-research",
      HANDOFF_OK: "true",
      HANDOFF_ISSUE: "42",
      HANDOFF_LABEL: "needs-exploration",
      HANDOFF_TRACE: "00-abc-def-01",
      GATE_TRACE: "00-gate-01",
    }),
    {
      shouldInvoke: true,
      issueNumber: "42",
      commandLabel: "needs-exploration",
      traceparent: "00-abc-def-01",
    },
  );

  assert.deepEqual(
    resolveTriageHandoff({
      EVENT_NAME: "workflow_run",
      EXPECTED_LABELS: "needs-exploration,needs-research",
      HANDOFF_OK: "true",
      HANDOFF_ISSUE: "43",
      HANDOFF_LABEL: "needs-research",
      GATE_TRACE: "00-gate-02",
    }),
    {
      shouldInvoke: true,
      issueNumber: "43",
      commandLabel: "needs-research",
      traceparent: "00-gate-02",
    },
  );

  assert.deepEqual(
    resolveTriageHandoff({
      EVENT_NAME: "workflow_run",
      EXPECTED_LABEL: "needs-research",
      HANDOFF_OK: "true",
      HANDOFF_ISSUE: "42",
      HANDOFF_LABEL: "needs-exploration",
    }),
    { shouldInvoke: false },
  );

  assert.deepEqual(
    resolveTriageHandoff({
      EVENT_NAME: "workflow_dispatch",
      EXPECTED_LABELS: "needs-exploration,needs-research",
      INPUT_ISSUE: "99",
      INPUT_LABEL: "needs-research",
      GATE_TRACE: "00-gate-01",
    }),
    {
      shouldInvoke: true,
      issueNumber: "99",
      commandLabel: "needs-research",
      traceparent: "00-gate-01",
    },
  );

  assert.deepEqual(
    resolveTriageHandoff({
      EVENT_NAME: "workflow_dispatch",
      EXPECTED_LABELS: "needs-exploration,needs-research",
      INPUT_ISSUE: "99",
      INPUT_LABEL: "unrelated-label",
    }),
    { shouldInvoke: false },
  );

  assert.deepEqual(
    resolveTriageHandoff({
      EVENT_NAME: "workflow_dispatch",
      EXPECTED_LABEL: "needs-research",
      INPUT_ISSUE: "0",
    }),
    { shouldInvoke: false },
  );
});
