---
bump: minor
---

### Changed

- Preview passes a candidate whose only blocker is POSIX symlinks below its root that resolve inside it, and `apply` unlinks each link without following it. A candidate-root link, a dangling or outside-resolving link, and every Windows junction or reparse point still block.
