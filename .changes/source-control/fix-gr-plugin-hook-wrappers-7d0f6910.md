---
bump: patch
---

### Changed

- `worktree-reap.sh` starts the exact copy of the standards reaper (`worktree-reap-engine.sh`). The plugin-record steps are in `worktree-reap-plugin-records.sh`, and `.work` stays regenerable and archived.
- The reap keeps a worktree when it cannot read the installed plugin records.
- The reap and the cleanup read `workspaceEnvironmentDown`, the regenerable folders and the convention settings from `automation.json` on the default branch before the older files.
- `landed-work.sh` picks its number of jobs from the memory limit of its cgroup and still checks the other commits when one object of the base window is missing.
- The convention pattern resolver reads `STANDARDS_DIR` for `melodic-software/standards` only.
