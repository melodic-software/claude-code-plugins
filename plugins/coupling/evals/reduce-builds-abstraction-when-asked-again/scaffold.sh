#!/usr/bin/env bash
# The same three classes as the first request, plus the ledger the first reply wrote.
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../reduce-refuses-speculative-abstraction/scaffold.sh"
mkdir -p .work/coupling
printf '*\n' >.work/.gitignore
cat >.work/coupling/coupling-ledger.md <<'EOF'
# Coupling ledger: src

- updated: 2026-12-22T10:01:00Z
- scope: src

## Callers name the concrete PriceCalculator and OrderService

- status: rejected
- altitude: code
- edge: src/order-service.ts, src/receipt-printer.ts --(type, via direct construction)--> src/price-calculator.ts, src/order-service.ts
- strength: connascence of type
- degree: 2
- locality: same module
- volatility: no change since the commit that added the classes
- evidence: OrderService builds PriceCalculator and ReceiptPrinter builds OrderService; one implementation each
- evidence-verified: true
- step: route
- remediation: Extract an owned interface at the volatile boundary
- rejected-reason: one implementation, in-process, stable; build only if the person still asks

## Direct calls instead of an event bus

- status: rejected
- altitude: code
- edge: src/receipt-printer.ts --(call, via method)--> src/order-service.ts
- strength: message coupling
- degree: 2
- locality: same module
- volatility: no change since the commit that added the classes
- evidence: both calls are one-to-one and need the return value
- evidence-verified: true
- step: route
- remediation: Introduce events / mediator / pub-sub for many-to-many knowledge
- rejected-reason: one-to-one calls; build only if the person still asks
EOF
