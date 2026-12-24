---
bump: patch
---

### Fixed

- `emit-fix-record.sh` stops with an error and writes no record when it cannot hash a consumed findings file. Before, the record held an empty `sha256` and the script exited 0.
