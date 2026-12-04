---
bump: minor
---

### Changed

- `describe_object` without a schema looks in the login's default schema, then in the one schema holding the name; a name held by several schemas is an error naming them, so an agent can describe a table by its name alone as before.
