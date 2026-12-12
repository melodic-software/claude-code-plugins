---
bump: patch
---

### Security

- `write` and `preview_write` now refuse a statement that writes to an object named with a database part (a three-part name such as `otherdb.dbo.t`, or an alias or common table expression over one) with `statement-refused`, naming the `cross-database-write` rule, before any connection. The check is the one the script tier already applies, so on SQL Server a write can no longer reach a database outside the allow-list.
