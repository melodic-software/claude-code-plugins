---
bump: patch
---

### Changed

- The worktree-add containment gate and claim hook now also recognize `git worktree add` when git comes from a variable bound to git earlier in the same command (`G=git; $G worktree add ...`) or from `git.exe`/`git.cmd` on any OS, through the shared hook library's git command-word resolver. A command substitution or unbound variable at the command position is still not treated as git there.
