---
bump: patch
---

### Fixed

- `list_databases` on Azure SQL Database reports a complete list for the server admin and the Microsoft Entra admin, who are `dbo` in `master`, and for a login that is a direct member of `##MS_DatabaseManager##` or `##MS_DefinitionReader##`; it called their lists incomplete because only `CREATE DATABASE` in `master` counted.
- The README's Scripts section says that on Azure SQL Database the first dry run of a schema change has logged more records than the commit after it, so the commit rolled back with `rolled-back-signature-mismatch`, and to run a fresh `script_dry_run` right before `script_commit`.
