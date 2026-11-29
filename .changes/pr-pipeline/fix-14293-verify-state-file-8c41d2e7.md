---
bump: patch
---

### Fixed

- `merge-holds.mjs verify-state <pr> <combined-status-file>` and the ci-status read helper's `verify_hold <number> <head> <status-file>` read the head's combined status from a file, not stdin. pr-verify's report-status and lift-verify-fail had piped the api-budget-wrapped `gh api` read into `verify-state`. On the runner its `readFileSync(0)` met a non-blocking stdin pipe before the buffered response arrived and failed with `EAGAIN`, so every already-judged re-post failed. report-status, lift-verify-fail, rerun-ci-status and CI Status's pr-verify step now write the status to a file first, as `lifters` reads its reviews.
