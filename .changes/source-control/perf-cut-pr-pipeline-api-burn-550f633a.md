---
bump: patch
---

### Fixed

- `babysit-prs`: widen `FULL_RUN_ALLOWANCE` from 50 to 80 minutes (135-minute default lane rerun lookback) so hourly `pr-merge.yml` sweeps do not miss failing full runs on main.
