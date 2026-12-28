---
bump: patch
---

### Fixed

- Read-only runs, reviews, `models`, `update` and `usage` now refuse, with exit `2` before
  anything starts, a CLI executable inside the workspace or linked into or out of it, such as
  `node_modules/.bin/codex` on `PATH`. Previously only write runs did. Running from a directory
  that contains the installation, such as your home directory, is refused too.
- Runs and reviews now refuse uncommitted agent configuration in the workspace before launch:
  untracked, ignored or modified files in `.agents/` (Antigravity) or `.codex/` (Codex), or in the
  files their links lead to. Outside a Git repository, any such directory is refused.
  Commit, stash or remove the files. Committed configuration runs as before.
