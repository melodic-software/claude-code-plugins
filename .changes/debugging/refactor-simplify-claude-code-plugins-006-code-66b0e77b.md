---
bump: patch
---

### Changed

- `trace_to_sqlite.py` builds its indexes after the rows are loaded, so large heap snapshots convert faster.
