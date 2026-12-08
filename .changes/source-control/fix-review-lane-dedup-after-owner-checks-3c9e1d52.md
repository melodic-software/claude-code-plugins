---
bump: patch
---

### Fixed

- The worktree review lane checks for a pull request already holding a worktree's commit only after the publish owner checks, so with publishing off or a foreign owner such a worktree stays kept as `publish-disabled` or `foreign-owner` instead of being released for removal.
