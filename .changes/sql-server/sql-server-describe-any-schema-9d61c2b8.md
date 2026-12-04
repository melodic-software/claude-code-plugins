---
bump: minor
---

### Added

- `/sql-server:setup check --effective` prints one `EFFECTIVE  <env>: <json>` line per environment with its settings after `defaults` are merged, so a config can be checked or diffed without merging by hand.
