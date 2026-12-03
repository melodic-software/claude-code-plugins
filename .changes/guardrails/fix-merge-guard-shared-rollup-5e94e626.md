---
bump: patch
---

### Fixed

- The merge guard judges check runs and commit statuses with the shared check rollup rule (`check-rollup.jq`): of several runs of one check, the last-created (highest id) stands, so a lower-id queued run cannot hide a failure from `--auto`; a completed run with no conclusion now holds as pending instead of passing; a status with no state holds as pending. Its policy layers (ignored checks, the skipped-run fallback, matrix supersession, the CI Status replacement) order runs the same way, and a missing rule file leaves the merge unchecked, never ready.
