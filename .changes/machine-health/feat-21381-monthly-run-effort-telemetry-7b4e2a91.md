---
bump: minor
---

### Added

- `setup`: added optional `-Effort` (`low|medium|high|xhigh|max`) parameter and status-file telemetry (`effort`, `model`, `cli_version`, `duration_ms`, `capped`) to `skills/setup/templates/monthly-run.ps1`, preserving the existing 5400 s timeout and unset effort defaults (#21381).
