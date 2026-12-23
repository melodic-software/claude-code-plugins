---
bump: patch
---

### Fixed

- `reference/reject-list-gaps.md` and the `/sql-server:setup check --connect` linked-server warning say what can reach a linked server from a read: a synonym or a view that points at one. The read checks refuse a four-part name.
