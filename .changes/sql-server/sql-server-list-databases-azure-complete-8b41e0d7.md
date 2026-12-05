---
bump: patch
---

### Fixed

- `list_databases` on Azure SQL Database calls a list read from `master` complete unless the row cap stopped it, and no longer runs a permission check there. On Azure SQL Database `master` holds every database and the `public` role's default `VIEW ANY DATABASE` shows them to every login; the check could not see that permission and marked whole lists incomplete for logins that were not the server admin.
