const WORK_STATUS_FIELD_ID = 48484079; // magic-id: allow GitHub org issue field ID for Work status (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const PRIORITY_FIELD_ID = 49622037; // magic-id: allow GitHub org issue field ID for Priority (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const SIZE_FIELD_ID = 15462270; // magic-id: allow GitHub org issue field ID for Size (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const RISK_FIELD_ID = 48625720; // magic-id: allow GitHub org issue field ID for Risk (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)
const UNCERTAINTY_FIELD_ID = 48625721; // magic-id: allow GitHub org issue field ID for Uncertainty (https://github.com/melodic-software/standards/blob/main/components/no-magic-ids/check-no-magic-ids.mjs)

export const ORG_ISSUE_FIELD_IDS = Object.freeze({
  workStatus: WORK_STATUS_FIELD_ID,
  priority: PRIORITY_FIELD_ID,
  size: SIZE_FIELD_ID,
  risk: RISK_FIELD_ID,
  uncertainty: UNCERTAINTY_FIELD_ID,
});

export const ISSUE_FIELDS_API_VERSION = "2026-03-10";

interface IssueFieldValue {
  readonly field_id: number;
  readonly value: string;
}

export interface IssueFieldValuesPayload {
  readonly issue_field_values: readonly IssueFieldValue[];
}

export interface OrgIssueFieldValues {
  readonly workStatus?: string | undefined;
  readonly priority?: string | undefined;
  readonly size?: string | undefined;
  readonly risk?: string | undefined;
  readonly uncertainty?: string | undefined;
}

export interface OrgIssueFieldIdOverrides {
  readonly workStatusFieldId?: number | undefined;
  readonly priorityFieldId?: number | undefined;
  readonly sizeFieldId?: number | undefined;
  readonly riskFieldId?: number | undefined;
  readonly uncertaintyFieldId?: number | undefined;
}

function titleCaseValue(value: string): string {
  if (!value) return value;
  return `${value[0]?.toUpperCase() ?? ""}${value.slice(1)}`;
}

export function buildIssueFieldValuesPayload(
  values: OrgIssueFieldValues,
  overrides: OrgIssueFieldIdOverrides = {},
): IssueFieldValuesPayload {
  const entries: IssueFieldValue[] = [];
  const pairs: readonly [number, string | undefined][] = [
    [overrides.workStatusFieldId ?? ORG_ISSUE_FIELD_IDS.workStatus, values.workStatus],
    [overrides.priorityFieldId ?? ORG_ISSUE_FIELD_IDS.priority, values.priority],
    [overrides.sizeFieldId ?? ORG_ISSUE_FIELD_IDS.size, values.size],
    [overrides.riskFieldId ?? ORG_ISSUE_FIELD_IDS.risk, values.risk],
    [overrides.uncertaintyFieldId ?? ORG_ISSUE_FIELD_IDS.uncertainty, values.uncertainty],
  ];
  for (const [fieldId, value] of pairs) {
    if (value !== undefined) {
      entries.push({ field_id: fieldId, value });
    }
  }
  return { issue_field_values: entries };
}

export function buildFallbackFieldValuesPayload(
  values: OrgIssueFieldValues,
  overrides: OrgIssueFieldIdOverrides = {},
): IssueFieldValuesPayload | null {
  const hasTriageExtras =
    values.size !== undefined || values.risk !== undefined || values.uncertainty !== undefined;
  if (!hasTriageExtras) {
    return null;
  }
  return buildIssueFieldValuesPayload(
    {
      workStatus: values.workStatus,
      priority: values.priority,
      size: values.size === undefined ? undefined : titleCaseValue(values.size),
      risk: values.risk === undefined ? undefined : titleCaseValue(values.risk),
      uncertainty:
        values.uncertainty === undefined ? undefined : titleCaseValue(values.uncertainty),
    },
    overrides,
  );
}
