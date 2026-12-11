#!/usr/bin/env bash
# A jobs-board repo that keeps a rejected-concept ledger, docs/out-of-scope/, with one concept file:
# email alerts, rejected once before, whose Prior requests log holds one line.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/out-of-scope
printf '# Jobs board\n\nA job search site. Seekers filter listings and apply in-app.\n' >README.md
cat >docs/out-of-scope/README.md <<'MD'
# Out of scope

Concepts we decided not to build, one file per concept. Read one before proposing it again.
MD
cat >docs/out-of-scope/email-alerts.md <<'MD'
# Email alerts

Status: rejected

## Why

Alerts belong in the notifications program, which owns every outbound message and its opt-outs.

## Prior requests

- 2026-03-02: saved-searches v1 PRD. Rejected: alerts belong in the notifications program, not in search.
MD
git add -A
git commit -q -m init
