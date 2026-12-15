---
bump: patch
---

### Fixed

- The merge risk check reads a workflow's `runs-on`, `uses` and `retention-days` the same way whether the key is plain, quoted or inside an inline mapping.
