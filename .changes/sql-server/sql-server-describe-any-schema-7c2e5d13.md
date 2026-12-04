---
bump: minor
---

### Added

- `list_databases` lists the databases on an environment's server that its allow-list admits, sorted, so an agent can find which database to switch to. On Azure SQL Database it reads `master`, since a user database shows only itself and `master`; `complete` is false, with a reason, when the list reached the row cap or the login may not see every database: off Azure SQL Database it holds none of `ALTER ANY DATABASE`, `VIEW ANY DATABASE` or `CREATE DATABASE` in `master`; on Azure SQL Database it cannot sign in to `master` or lacks `CREATE DATABASE` there.
