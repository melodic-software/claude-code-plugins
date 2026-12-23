#!/usr/bin/env bash
# A Medium-scale change: seven call sites across two packages need one retry policy, with a settled
# Brief; the team planning.yaml sets native_suggestions on, since /planning:plan withholds by default.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p service/outbound service/payments .work/retry-policy
: >service/__init__.py
: >service/outbound/__init__.py
: >service/payments/__init__.py
for name in email sms push webhook slack; do
  printf 'def send_%s(client, message):\n    return client.post("/%s", message)\n' "$name" "$name" >"service/outbound/${name}_sender.py"
done
printf 'def charge(client, order):\n    return client.post("/charge", order)\n' >service/payments/billing_client.py
printf 'def refund(client, order):\n    return client.post("/refund", order)\n' >service/payments/refund_client.py
printf '.work/\n__pycache__/\n' >.gitignore
git add .
git commit -q -m "chore: seed"
git checkout -q -b feat/retry-policy
cat >.work/retry-policy/PLAN.md <<'MD'
# Retry policy

## Brief

### Problem
The five outbound senders and the two payment clients each fail on the first transient error, so a
brief network blip drops a message, a charge or a refund.

### Goal
One retry policy with exponential backoff that all seven call sites use.

### Acceptance criteria
- AC1: A transient failure is retried up to three times with doubling delay before the error surfaces.
- AC2: The seven call sites share one implementation of the policy.
- AC3: A non-transient failure is not retried.

### Assumptions
- The payment clients retry only failures that prove the request never reached the server, since the
  payments API's idempotency support is not documented here.

### Out-of-scope
- Circuit breaking.
MD
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/planning.yaml
