---
bump: minor
---

### Added

- `leave_merged_worktree_to_reaper` option, off by default: when on, `/source-control:pull-request merge` leaves a merged branch that is checked out in a linked worktree for `scripts/worktree-reap.sh` instead of deleting it with `git branch -D`, and reports that it did.
