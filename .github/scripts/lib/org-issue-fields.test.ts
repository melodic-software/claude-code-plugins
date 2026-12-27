// test-scope: .github/scripts/lib/org-issue-fields.ts
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  buildFallbackFieldValuesPayload,
  buildIssueFieldValuesPayload,
  ISSUE_FIELDS_API_VERSION,
  ORG_ISSUE_FIELD_IDS,
} from "./org-issue-fields.ts";

test("ORG_ISSUE_FIELD_IDS exposes the single canonical org field IDs and API version", () => {
  assert.deepEqual(ORG_ISSUE_FIELD_IDS, {
    workStatus: 48484079,
    priority: 49622037,
    size: 15462270,
    risk: 48625720,
    uncertainty: 48625721,
  });
  assert.equal(ISSUE_FIELDS_API_VERSION, "2026-03-10");
});

test("buildIssueFieldValuesPayload emits only defined fields in canonical order", () => {
  assert.deepEqual(
    buildIssueFieldValuesPayload({ workStatus: "needs-triage", priority: "critical" }),
    {
      issue_field_values: [
        { field_id: ORG_ISSUE_FIELD_IDS.workStatus, value: "needs-triage" },
        { field_id: ORG_ISSUE_FIELD_IDS.priority, value: "critical" },
      ],
    },
  );
  assert.deepEqual(
    buildIssueFieldValuesPayload({
      workStatus: "needs-triage",
      priority: "critical",
      size: "small",
      risk: "low",
      uncertainty: "known",
    }),
    {
      issue_field_values: [
        { field_id: ORG_ISSUE_FIELD_IDS.workStatus, value: "needs-triage" },
        { field_id: ORG_ISSUE_FIELD_IDS.priority, value: "critical" },
        { field_id: ORG_ISSUE_FIELD_IDS.size, value: "small" },
        { field_id: ORG_ISSUE_FIELD_IDS.risk, value: "low" },
        { field_id: ORG_ISSUE_FIELD_IDS.uncertainty, value: "known" },
      ],
    },
  );
  assert.deepEqual(
    buildIssueFieldValuesPayload(
      { workStatus: "needs-triage", priority: "high" },
      { workStatusFieldId: 101, priorityFieldId: 202 },
    ),
    {
      issue_field_values: [
        { field_id: 101, value: "needs-triage" },
        { field_id: 202, value: "high" },
      ],
    },
  );
});

test("buildFallbackFieldValuesPayload returns null for 2-field payloads and Title-cases triage extras", () => {
  assert.equal(
    buildFallbackFieldValuesPayload({ workStatus: "needs-triage", priority: "critical" }),
    null,
  );
  assert.deepEqual(
    buildFallbackFieldValuesPayload({
      workStatus: "needs-triage",
      priority: "critical",
      size: "small",
      risk: "low",
      uncertainty: "known",
    }),
    {
      issue_field_values: [
        { field_id: ORG_ISSUE_FIELD_IDS.workStatus, value: "needs-triage" },
        { field_id: ORG_ISSUE_FIELD_IDS.priority, value: "critical" },
        { field_id: ORG_ISSUE_FIELD_IDS.size, value: "Small" },
        { field_id: ORG_ISSUE_FIELD_IDS.risk, value: "Low" },
        { field_id: ORG_ISSUE_FIELD_IDS.uncertainty, value: "Known" },
      ],
    },
  );
});
