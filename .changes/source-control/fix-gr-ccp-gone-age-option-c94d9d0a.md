---
bump: minor
---

### Added

- New option `worktree_gone_after_hours`: hours since the last commit before `worktree-reap.sh` removes a landed worktree whose upstream branch is gone. The reaper already uses this age, with a default of 1 hour; set the option to change it. A landed worktree on any other branch keeps `worktree_reap_after_hours` (default 48).
- `worktree-cleanup.sh` uses `worktree_gone_after_hours` for such a worktree when the option is set. When it is not set, the script keeps its `--reap-after-hours` age.
