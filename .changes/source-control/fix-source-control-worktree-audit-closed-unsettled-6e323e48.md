---
bump: patch
---

### Fixed

- **`worktree-audit.py` lists a worktree whose pull request was closed without merging.** Its work never landed, so only a merged pull request that holds HEAD, on a clean tree, settles a worktree; any such merged pull request counts, even behind a newer closed one, and one whose head cannot be checked leaves the row unresolved.
- **`worktree-audit.py` reports a directory it cannot read.** Each one is its own `UNREADABLE` row with its path and error, and the run exits 4, so a whole-set claim cannot rest on a partial set.
