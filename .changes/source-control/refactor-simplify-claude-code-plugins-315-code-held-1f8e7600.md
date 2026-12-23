---
bump: patch
---

### Changed

- Worktree cleanup and reaping skip the full file scan of worktrees used within the last day, and `convert-bump-to-fragment.sh` looks only at plugins that changed. Results are the same.
