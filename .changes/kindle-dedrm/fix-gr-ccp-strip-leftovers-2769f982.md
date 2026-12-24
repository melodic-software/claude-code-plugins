---
bump: patch
---

### Fixed

- `status.sh` and `sync-finalize.sh` name the Windows variable that is missing when they run outside Git Bash on Windows.
- `status.sh` counts synced books by file name, so a name with a line break counts once.
