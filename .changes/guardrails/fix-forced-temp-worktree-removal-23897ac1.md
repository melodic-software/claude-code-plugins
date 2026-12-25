---
bump: minor
---

### Changed

- `block-root-delete-target` refuses `git worktree remove --force` of a locked worktree, and of one with a detached commit that no branch or remote has, also under a temp root. (#23897)

### Fixed

- `block-root-delete-target` allows `git -C <repository> worktree remove --force <worktree>` for a linked worktree under a temp root, also when the command sets the repository or the worktree in a variable. (#23897)
