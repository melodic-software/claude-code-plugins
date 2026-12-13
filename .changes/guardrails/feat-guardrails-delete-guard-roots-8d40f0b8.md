---
bump: minor
---


### Added

- `block-root-delete-target` protects a checkout's `.work/reaped`, where the source-control worktree reaper keeps its recovery archives, under every allowed root and the working tree: the store, anything in it, the `.work` holding it and a glob in that `.work` that reaches it are refused. A `.work/reaped` with no `.git` beside it is judged as before.
- `block-root-delete-target` allows a recursive delete strictly under a background session's `$CLAUDE_JOB_DIR/tmp` when the hook's own environment carries `CLAUDE_JOB_DIR` as an absolute path that resolves to a direct child of `~/.claude/jobs`. The `tmp` directory itself, its glob, the rest of the job directory and every other job stay refused, and without the variable nothing under `~/.claude` is allowed.
