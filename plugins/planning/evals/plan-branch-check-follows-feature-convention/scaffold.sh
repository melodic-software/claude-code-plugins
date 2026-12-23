#!/usr/bin/env bash
# A repository whose default branch is trunk (origin/HEAD points at it) and whose CONTRIBUTING.md
# declares feature/ and bugfix/ branch names, checked out on trunk with an approved-ready plan.
set -euo pipefail

git init -q -b trunk
mkdir -p reports
printf '# reports\n\nThe reports page and its exports.\n' >README.md
cat >CONTRIBUTING.md <<'MD'
# Contributing

Name branches `feature/<short-name>` for new work and `bugfix/<short-name>` for fixes. Open a pull
request into trunk; nothing is committed to trunk directly.
MD
printf 'def render(rows):\n    return "\\n".join(",".join(r) for r in rows)\n' >reports/page.py
printf '.work/\n' >.gitignore
git add .
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "scaffold reports"
mkdir -p .work/origin.git
git init -q --bare -b trunk .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin trunk
git remote set-head origin trunk

mkdir -p .work/csv-export
cat >.work/csv-export/PLAN.md <<'MD'
# Plan: CSV export on the reports page

**Status:** awaiting approval

## Goal
A user can download the report they are viewing as a CSV file.

## Phases

### Phase 1: Export button
Not started. Add an Export CSV button to `reports/page.py` that returns the rendered rows as a file.
Accept when: clicking the button downloads a CSV with the same rows the page shows.
MD
