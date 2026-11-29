---
bump: patch
---

### Changed

- The merge guard reads a pull request whose only failure is CI Status's pr-verify hold for this head (its annotations), plus a `pr-verify` commit status, as waiting on pr-verify's verdict: a judged author's head with no pass refuses with `no-verify-pass` or `verify-fail` instead of `not-ready` with "fix failing checks". Any other CI Status failure, or a hold line for another head or pull request, still reads `not-ready`. Once pr-verify has passed the head, or a trusted approval lifts its FAIL, it refuses with `no-verify-pass` until CI Status re-runs on that, and past the 30-minute wait reads `not-ready` with CI Status as the failing check. A pr-verify read that fails on that path reads `not-ready` too, never `UNCHECKED`, so the guard fails closed there. The `plugins/guardrails/README.md` merge-guard row describes this.
