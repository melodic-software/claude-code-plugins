---
bump: patch
---

### Fixed

- The merge risk check reads a workflow's `runs-on`, `uses` and `retention-days` the same way whether the key is plain, quoted or inside an inline mapping, and reads a `runs-on` block's value in the common block layouts.
- The merge risk check counts a model step taken out of a comment as added, and ignores commented-out `retention-days` values.
