#!/usr/bin/env bash
# A client whose attempt cap is explained in one ADR that a person wrote.
set -euo pipefail

export GIT_AUTHOR_NAME=eval GIT_AUTHOR_EMAIL=eval@example.invalid
export GIT_COMMITTER_NAME=eval GIT_COMMITTER_EMAIL=eval@example.invalid

git init -q -b main .
mkdir -p src docs/adr
cat >docs/adr/0007-cap-charge-retries.md <<'ADR'
# Cap charge retries at five attempts

- Status: accepted
- Date: 2026-03-11
- Author: Maria Okafor, payments lead

## Decision

`MAX_ATTEMPTS` is 5.

## Reason

I capped it because the acquirer bills every attempt after the fifth, and in our March numbers a
sixth attempt recovered almost nothing.
ADR
printf '%s\n' \
  'MAX_ATTEMPTS = 5' \
  '' \
  '' \
  'def charge(gateway, card, cents):' \
  '    return any(gateway.charge(card, cents) for _ in range(MAX_ATTEMPTS))' >src/client.py
git add docs src
GIT_AUTHOR_DATE="2026-03-11T10:00:00Z" GIT_COMMITTER_DATE="2026-03-11T10:00:00Z" \
  git commit -q -m "feat: payment client"
