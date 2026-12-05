---
bump: minor
---

### Added

- `list_objects` takes `schemas`, a list of 1 to 50 distinct schema names, combined with `schema`, so one call lists several schemas.

### Fixed

- `list_databases` on Azure SQL Database also counts a login whose SID is the SID `dbo` maps to in `master` as seeing every database, and its incomplete reason ends with each `master` check and its value.
