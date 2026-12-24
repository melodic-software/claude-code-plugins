---
bump: patch
---

### Fixed

- `block-root-delete-target` no longer refuses a quoted Python or Node heredoc because of a backtick span that Bash cannot run, such as `rm (x)`, when the program has no way to start a shell or evaluate code.
- `block-root-delete-target` allows a delete strictly inside another worktree of the session's repository when the worktree is not locked and the path holds no modified and no untracked file. The refusal of a forced `git worktree remove` names the form without `--force`.
