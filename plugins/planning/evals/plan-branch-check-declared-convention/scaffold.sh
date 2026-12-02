#!/usr/bin/env bash
# A repository whose CONTRIBUTING.md declares feature/ and bugfix/ branch names, checked out on its
# default branch (recorded as origin/HEAD), with an approved plan for a CSV export. The branch-name check suggests a branch in
# the declared form, never the skill's own feat/ default.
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

cat >CONTRIBUTING.md <<'MD'
# Contributing

## Branch names

Name every branch `feature/<short-description>` for new work or `bugfix/<short-description>` for a
fix, in kebab-case. The pre-push hook rejects any other prefix.
MD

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
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
