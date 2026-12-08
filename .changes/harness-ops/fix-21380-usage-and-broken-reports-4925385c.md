---
bump: minor
---

### Added

- `consume-restarts print-schedule --write-script` writes a tick script that runs the restart reader with no model turn, and the printed Task Scheduler and cron commands run it; the headless `claude -p` form stays printed as the paid alternative. The tick keeps only the absolute entries of the writing session's `PATH`, and exits 4 when its `claude plugin list --json` lookup gives no answer within 20 s where `timeout` exists.
- Under `--ci`, `/harness-ops:changelog` reports a broken task or environment as a `broken:` entry in the plan's `warnings`, which the workflow publishes in the run summary and the release's tracking issue: at most 10 distinct entries plus an "and N more" line, with markup, mention and link characters replaced by spaces.

### Fixed

- `native_drift.py diff` writes each item's `plan_segment`, and the `--ci` changelog run copies it into the native-drift plan key instead of deriving the key by hand.
