---
bump: patch
---

### Fixed

- `list_databases` on Azure SQL Database reports a complete list for the server admin and the Microsoft Entra admin, who are `dbo` in `master`, and for a login that is a direct member of `##MS_DatabaseManager##` or `##MS_DefinitionReader##`; it called their lists incomplete because only `CREATE DATABASE` in `master` counted.
