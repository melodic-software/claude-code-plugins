---
bump: patch
---

### Changed

- The worktree-add containment gate and claim hook now also recognize `git worktree add` when git comes behind a variable, a command substitution or a path to `git.exe`/`git.cmd`, through the shared hook library's git command-word resolver.
