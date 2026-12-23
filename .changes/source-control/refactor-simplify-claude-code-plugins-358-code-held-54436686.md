---
bump: patch
---

### Changed

- Worktree cleanup and reap share their recovery-archive, relock and removal steps instead of repeating them, and the in-use scan no longer resolves the same path twice; behavior is unchanged.
