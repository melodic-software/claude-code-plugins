---
bump: minor
---

### Added

- `list_databases` lists the databases on an environment's server that its allow-list admits, sorted, so an agent can find which database to switch to. On Azure SQL Database it reads `master`, since a user database shows only itself and `master`; `complete` is false, with a reason, when the login cannot read `master`, lacks `VIEW ANY DATABASE`, or the list reached the row cap.
