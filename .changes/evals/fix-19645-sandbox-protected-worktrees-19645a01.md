---
bump: patch
---

### Fixed

- `run-validity.py` now includes `.git/worktrees` and the other workspace paths reported by Claude Code's `/sandbox` Config tab (`Writes denied`) in `SANDBOX_PROTECTED` and resolves absolute workspace-rooted targets against the run's workspace (`cwd` or `<sandbox>/home/cwd`), so read-only refusals on those write-protected paths (such as `git` reporting `<workspace>/.git/worktrees/<name>/index.lock: Read-only file system`) no longer mark eval runs `INVALID` while `TMPDIR` and unprotected paths (`.github/workflows`, `scripts/`, `dist/`) still fail.
