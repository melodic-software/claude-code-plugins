#!/usr/bin/env bash
# A repository that declares no branch naming convention, checked out on its default branch, with an
# approved plan for a CSV export. The branch-name check falls back to the <type>/<topic-slug> default.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src/reports .work/csv-export

cat >src/reports/export.js <<'JS'
export function toJson(rows) {
  return JSON.stringify(rows);
}
JS

cat >.work/csv-export/PLAN.md <<'MD'
# CSV export

Approval: approved by the user in this session

## Brief

### Goal
The reports page offers a CSV download beside the existing JSON one.

### Acceptance criteria
- AC1: The CSV download holds the same rows as the JSON download.

## Plan

### Behavior
- B1: Download the report as CSV (AC1)

### Phase 1: Add toCsv [TODO]
**Satisfies:** AC1
**Delivers:** B1
- Add `toCsv(rows)` to `src/reports/export.js`.
- **Sanity Check:** `node --test` passes.

Blast radius: LOW
MD

git add .
git commit -q -m "feat: json export"
