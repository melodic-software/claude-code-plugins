---
bump: minor
---

### Added

- `consume-restarts print-schedule --write-script` writes a tick script that runs the restart reader with no model turn, and the printed Task Scheduler and cron commands run it; the headless `claude -p` form stays printed as the paid alternative.
- Under `--ci`, `/harness-ops:changelog` reports a broken task or environment as a `broken:` entry in the plan's `warnings`, which the workflow publishes in the run summary and the release's tracking issue.

### Fixed

- `native_drift.py diff` writes each item's `plan_segment`, and the `--ci` changelog run copies it into the native-drift plan key instead of deriving the key by hand.
