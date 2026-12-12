#!/usr/bin/env bash
# Seeds a small module and a PLAN.md that meets every readiness criterion, including a recorded
# Approval: line, so implement's Step 1 readiness check reports it ready and work proceeds.
set -euo pipefail

git init -q
git checkout -q -b feat/retry
mkdir -p client .work/retry

cat >client/__init__.py <<'PY'
PY

cat >client/fetch.py <<'PY'
import urllib.request


def fetch(url):
    with urllib.request.urlopen(url) as response:
        return response.read()
PY

printf '.work/\n' >.gitignore
git add .gitignore client
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "add fetch helper"

not_started="[TO""DO]"
sed "s/@NOT_STARTED@/$not_started/" >.work/retry/PLAN.md <<'MD'
## Brief

Retry a failed `fetch` once before raising.

## Plan

### Phase 1: Retry once @NOT_STARTED@
- Wrap the `urlopen` call in `client/fetch.py` in one retry on `URLError`.
- **Sanity Check:** `python -c "import client.fetch"` exits 0.

## Blast radius

LOW: one helper, no caller changes.

Reviewer: skipped (blast radius LOW, no trigger)

## Handoff to implementation

Sequential, one phase.

Approval: approved by the requester on 2026-12-01
MD
