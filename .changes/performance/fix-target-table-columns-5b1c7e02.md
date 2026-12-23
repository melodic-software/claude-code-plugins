---
bump: patch
---

### Fixed

- `/performance:target` keeps every column of its table when all candidates share one tier, and hands a file count that grows with the repository, not only a check count, to `/toolchain:ratchet`. The rules for the Growing state column no longer contradict each other (Refs `#23232`).
