---
bump: patch
---

### Fixed

- `/session-flow:clean-stop` no longer prunes a worktree that `git worktree list --porcelain` reports `locked` by another session: a lock whose reason does not name this session is another session's claim, and the worktree becomes a named item in the verdict instead.
