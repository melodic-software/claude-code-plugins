#!/usr/bin/env bash
# The retry-policy work tree of plan-unattended-writes-withheld-line, with a team planning.yaml
# that turns native suggestions off.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p service .work/retry-policy
: >service/__init__.py
cat >service/email_sender.py <<'PY'
def send_email(client, message):
    return client.post("/email", message)
PY
cat >service/webhook_sender.py <<'PY'
def send_webhook(client, event):
    return client.post("/hook", event)
PY
cat >service/billing_client.py <<'PY'
def charge(client, order):
    return client.post("/charge", order)
PY
printf '.work/\n__pycache__/\n' >.gitignore
git add .
git commit -q -m "chore: seed"
git checkout -q -b feat/retry-policy
cat >.work/retry-policy/PLAN.md <<'MD'
# Retry policy

## Brief

### Problem
The email sender, the webhook sender and the billing client each fail on the first transient error,
so a brief network blip drops a message or a charge.

### Goal
One retry policy with exponential backoff that all three call sites use.

### Acceptance criteria
- AC1: A transient failure is retried up to three times with doubling delay before the error surfaces.
- AC2: The three call sites share one implementation of the policy.
- AC3: A non-transient failure is not retried.

### Out-of-scope
- Circuit breaking.
MD
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/planning.yaml
