---
bump: patch
---

### Fixed

- **compress reports `lint=unresolved` for a whole-repo lint failure that names no file, even when the failure count is unchanged or the failing file can be inferred.** `lint=PASS` with pre-existing failures applies only to failures the lint output names.
