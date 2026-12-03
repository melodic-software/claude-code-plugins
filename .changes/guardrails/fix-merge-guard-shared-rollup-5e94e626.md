---
bump: patch
---

### Fixed

- The merge guard judges check runs and commit statuses with the shared check rollup rule (`check-rollup.jq`): of several runs of one check, the latest-started stands, not the highest id; a completed run with no conclusion now holds as pending instead of passing; a status with no state holds as pending. Its policy layers (ignored checks, the skipped-run fallback, matrix supersession, the CI Status replacement) order runs by the same sort value, and a missing rule file leaves the merge unchecked, never ready.
