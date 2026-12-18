---
bump: patch
---

### Fixed

- `worktree-claim.sh stale` and the reaper's process scan no longer refuse every proof on a host running a non-dumpable process of the same user, such as `ssh-agent`: that process's absolute-path arguments stand in for its unreadable working directory and open files. A non-dumpable process that works in a worktree without naming it by absolute path is not seen.
