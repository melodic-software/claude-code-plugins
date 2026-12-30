---
bump: patch
---

### Changed

- `worktree-cleanup.sh` takes its hardened Git settings, its host lock, its scan roots and its check of the Windows process list from the library that `worktree-reap.sh` uses. What it removes and keeps does not change.

### Fixed

- A listing of Windows processes over 64 KB no longer blocks the check for worktrees in use.
