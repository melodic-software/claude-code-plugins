---
bump: patch
---

### Fixed

- The daily worktree reaper no longer removes a worktree holding untracked or ignored files changed after the worktree was created, such as plans and notes under `.work/`. The new `worktree-held-files.sh` lists those files by status-change time (ctime) against the birth time of the worktree's admin directory, so a file copied in with its old modification time still counts. It skips regenerable and build-output folders (`node_modules`, `.venv`, caches, `bin`, `obj`, `dist`, `build`, `out`, `target`, `coverage` and the like), `.claude/settings.local.json`, files recorded in `carried.index`, and files identical to the main checkout's copy. Held files send the worktree to review as `held-files`, and an unreadable creation time sends it as `held-files-unreadable`. The reaper checks again just before each removal.
