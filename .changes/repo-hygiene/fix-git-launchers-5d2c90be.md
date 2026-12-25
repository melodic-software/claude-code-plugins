---
bump: patch
---

### Fixed

- The clean skill's destructive-command guard reads the script in `bash -euo pipefail -c '…'`; it took `pipefail` for the script before. (#24072)
