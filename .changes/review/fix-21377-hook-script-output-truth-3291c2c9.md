---
bump: patch
---

### Fixed

- `/review:merge-risk` reads a `pr.diff` too large for one Read to its last line, and the single checker's brief returns a `Diff coverage` row for any part it could not read.
