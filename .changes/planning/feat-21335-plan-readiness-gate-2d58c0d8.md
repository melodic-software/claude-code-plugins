---
bump: minor
---

### Added

- `/planning:plan ready <PLAN.md>` runs `scripts/check-plan-ready.sh`, a readiness check for implementation: it exits non-zero and names each failing criterion unless the plan records an `Approval:` line (through `check-plan-outcome.sh --approval-only`), its interview ledger has no open question, `check-plan-outcome.sh` passes, and a MEDIUM or higher blast radius did not skip the plan review.
