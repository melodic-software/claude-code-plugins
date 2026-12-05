---
bump: patch
---

### Fixed

- `list_databases` on Azure SQL Database calls a list read from `master` complete unless the row cap stopped it, and no longer runs a permission check there. On Azure SQL Database `master` holds every database and the `public` role's default `VIEW ANY DATABASE` shows them to every login; the removed check could not see that permission, so it marked whole lists incomplete for every login that held none of the grants it checked.
