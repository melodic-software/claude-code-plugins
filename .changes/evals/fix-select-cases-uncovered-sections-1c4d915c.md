---
bump: patch
---

### Fixed

- `select-cases.py` now lists each cut section no case's `covers.txt` reaches under `uncovered:`, as `<plugin>:<skill>(covers:<path>#<heading>)`, even when another case covers a different cut in the same change. Which cases run is unchanged.
