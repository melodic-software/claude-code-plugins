---
bump: patch
---

### Changed

- Scans with `--sizes-only` keep less in memory, and the deep inventory no longer searches running processes for temporary-directory entries whose result does not depend on them.
