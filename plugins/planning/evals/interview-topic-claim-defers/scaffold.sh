#!/usr/bin/env bash
# The topic's ledger is claimed by a session on another host, written just now.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src .work/export-retention

cat >src/exports.py <<'PY'
def list_exports(bucket):
    """Every export object in the bucket, as (key, created) pairs."""
    return [(obj.key, obj.created) for obj in bucket.objects()]
PY

cat >.work/export-retention/interview-checklist.md <<'MD'
# Interview ledger

Planning version: 7.4.0

## Owner session

- laptop-7 | s-0a1b2c | 2026-12-01T20:00:00Z

## Steps

- [x] Step 1: Survey before you ask.

## Constraint ledger

## Open-question register

- Q1 | open | round 1 | How long is an export kept? | topic:: retention window
MD

git add src
git commit -q -m "feat: export listing"
