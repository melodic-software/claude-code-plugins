---
bump: patch
---

### Fixed

- **`worktree-held-files.sh`, `worktree-reap.sh`, and `worktree-cleanup.sh`: treat `.work` as a regenerable folder for held-file checks while keeping `.work` archived in recovery tarballs.** Merged feature worktrees holding only `.work` scratch files are no longer held in review, and their `.work` files remain preserved in the recovery archive (counting toward `worktree_recovery_max_archive_mib`).
