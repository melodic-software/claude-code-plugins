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
  files their links lead to, including links to another Git checkout. Outside a Git repository, any
  such directory is refused. The refusal names the file, its state and the fix. Committed
  configuration runs as before.
- The runner's Git commands now ignore inherited `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and
  similar variables, so they always read the repository the command runs in.
- A checkout whose directory name ends in a space now resolves to its real root.
- Messages keep repeated spaces, so a file name with two spaces is printed as it is.
