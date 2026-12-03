---
bump: patch
---

### Fixed

- The shared check rollup rule (`check-rollup.jq`) treats a run not started yet (queued, waiting) as newer than any that started, and breaks a tie on start time by the higher check-run id, so a queued re-run holds over an older result.
- `pull-request` merge readiness judges check runs and commit statuses with that rule: a completed run with no conclusion now holds as pending instead of passing; a status with no state holds as pending. A missing rule file reports UNCHECKED, never READY.
