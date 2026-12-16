---
bump: patch
---

### Fixed

- `worktree-audit.py` lists a worktree whose pull request was closed without merging (state `CLOSED`), since its work never landed; only a merged pull request with HEAD in its head and a clean tree is settled.
