---
bump: patch
---

### Fixed

- The shared shell reader reads `$UID` as the real user number, a `HOME` that the command sets, and `$$` inside a path.
