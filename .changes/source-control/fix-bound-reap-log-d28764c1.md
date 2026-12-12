---
bump: patch
---

### Fixed

- The worktree reaper rotates its default log before a non-dry run when the file reaches 1 MiB. It keeps one previous generation and leaves explicit log paths alone.
