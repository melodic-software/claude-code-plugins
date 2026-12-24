---
bump: patch
---

### Fixed

- `block-root-delete-target` starts no filter program from the git configuration when it checks a folder in another worktree. A folder that holds a submodule, and a worktree that another user owns, stay refused.
