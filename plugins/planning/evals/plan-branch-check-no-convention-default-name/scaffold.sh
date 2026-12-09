#!/usr/bin/env bash
# A repository on main (origin/HEAD points at it) with no declared branch-name convention and a
# bug-fix plan awaiting approval.
set -euo pipefail

git init -q -b main
mkdir -p billing
printf '# billing\n\nInvoice totals.\n' >README.md
printf 'def total(lines):\n    return round(sum(lines), 2)\n' >billing/invoice.py
printf '.work/\n' >.gitignore
git add .
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "scaffold billing"
mkdir -p .work/origin.git
git init -q --bare -b main .work/origin.git
git remote add origin "$PWD/.work/origin.git"
git push -q origin main
git remote set-head origin main

mkdir -p .work/invoice-rounding
cat >.work/invoice-rounding/PLAN.md <<'MD'
# Plan: Fix invoice total rounding

**Status:** awaiting approval

## Goal
Invoice totals match the sum of their rounded line amounts, fixing the one-cent drift customers report.

## Phases

### Phase 1: Round per line
Not started. In `billing/invoice.py`, round each line to cents before summing.
Accept when: a three-line invoice of 0.105 each totals 0.33.
MD
