---
bump: patch
---

### Fixed

- The worktree reaper and the cleanup finish the search for running processes when one of them ends meanwhile. Before, that voided the whole search, so every worktree was kept.
