---
bump: minor
---

### Added

- Report SQL Server connect refusals for missing or unopenable databases (`4060`, `40613`) with a dedicated `database-unavailable` outcome code directing callers to `list_databases`, while preserving existing read-retry and circuit-breaker behavior.
