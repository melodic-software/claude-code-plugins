---
bump: patch
---

### Changed

- The pull-request skill's merge readiness check reads a pull request whose only failure is CI Status's pr-verify hold for this head (its annotations), plus a `pr-verify` commit status, as waiting on pr-verify's verdict: a judged author's head with no pass refuses with `no-verify-pass` or `verify-fail` instead of `not-ready` with "fix failing checks". Any other CI Status failure, or a hold line for another head or pull request, still reads `not-ready`.
- `reference/merge.md` says `no-verify-pass` also covers a required check held only on its pr-verify pass, and that the end of the 30-minute wait reads `BLOCKED not-ready` naming that check while it still holds the head.
