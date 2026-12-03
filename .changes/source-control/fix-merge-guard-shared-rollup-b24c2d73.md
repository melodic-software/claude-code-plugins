---
bump: patch
---

### Fixed

- `pull-request` merge readiness judges check runs and commit statuses with the shared check rollup rule (`check-rollup.jq`): of several runs of one check, the latest-started stands, not the highest id; a completed run with no conclusion now holds as pending instead of passing; a status with no state holds as pending. A missing rule file reports UNCHECKED, never READY.
