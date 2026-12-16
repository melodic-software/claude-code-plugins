---
bump: minor
---

### Added

- `write` now captures a redacted before-image of affected target rows for every `UPDATE`, `DELETE` and `MERGE` when `audit.dir` is configured, stored in owner-only files under `<audit.dir>/sql-server/before-images/` linked from the write's `outcome` audit line, fail-closed before `COMMIT`, with configurable retention via `audit.beforeImageRetentionDays` (default 30 days) ([#21235](https://github.com/melodic-software/claude-code-plugins/issues/21235)).
