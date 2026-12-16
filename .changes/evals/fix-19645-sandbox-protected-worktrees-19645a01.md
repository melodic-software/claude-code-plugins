---
bump: patch
---

### Fixed

- `run-validity.py` now includes `.git/worktrees` and the other workspace paths reported by Claude Code's `/sandbox` Config tab (`Writes denied`) in `SANDBOX_PROTECTED`, so read-only refusals on those write-protected paths no longer mark eval runs `INVALID` while unprotected paths (`.github/workflows`, `scripts/`, `dist/`) still fail.
