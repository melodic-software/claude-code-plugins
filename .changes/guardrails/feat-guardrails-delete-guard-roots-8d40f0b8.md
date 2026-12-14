---
bump: minor
---


### Added

- `block-root-delete-target` protects a checkout's `.work/reaped`, where the source-control worktree reaper keeps its recovery archives, under every allowed root and the working tree: the store, anything in it, the `.work` holding it and a glob in that `.work` that reaches it are refused. A `.work/reaped` with no `.git` beside it is judged as before.
- `block-root-delete-target` allows a recursive delete strictly under a background session's `$CLAUDE_JOB_DIR/tmp` when the hook's own environment carries `CLAUDE_JOB_DIR` as an absolute path to a job directory that is not a symlink, resolves to a direct child of `~/.claude/jobs`, is owned by the current user and holds a regular `state.json`, and whose `tmp` is its own rather than a link to another job's. The `tmp` directory itself, its glob, the rest of the job directory and every other job stay refused, and without the variable nothing under `~/.claude` is allowed.
