---
bump: patch
---

### Changed

- The pull-request skill's merge readiness check reads a pull request whose only failure is CI Status's pr-verify hold for this head (its annotations), plus a `pr-verify` commit status, as waiting on pr-verify's verdict: a judged author's head with no pass refuses with `no-verify-pass` or `verify-fail` instead of `not-ready` with "fix failing checks". Once pr-verify has passed the head, or a trusted approval lifts its FAIL, it refuses with `no-verify-pass` until CI Status re-runs on that, and past the 30-minute wait reads `not-ready` with CI Status as the failing check; a pr-verify read that fails on that path reads `not-ready` too, never `UNCHECKED`. Any other CI Status failure, or a hold line for another head or pull request, still reads `not-ready`.
- `reference/merge.md` says `no-verify-pass` also covers a required check held only on its pr-verify pass, before or after that pass lands, and that the end of the 30-minute wait reads `BLOCKED not-ready` naming that check while it still holds the head; the GitHub provider's `merge.md` says the same of `no-verify-pass`.
