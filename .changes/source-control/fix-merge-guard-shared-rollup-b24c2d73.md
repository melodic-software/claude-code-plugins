---
bump: patch
---

### Fixed

- The shared check rollup rule (`check-rollup.jq`) keeps the last-created run of each check (highest check-run id; start time only for a row with no id), so a queued run with a lower id no longer hides a newer failure.
- `pull-request` merge readiness judges check runs and commit statuses with that rule: a completed run with no conclusion now holds as pending instead of passing; a status with no state holds as pending. A missing rule file reports UNCHECKED, never READY.
