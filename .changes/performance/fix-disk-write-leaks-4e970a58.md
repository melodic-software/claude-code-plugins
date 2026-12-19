---
bump: patch
---

### Fixed

- `spawn-census.sh`: the shim example uses `%LOCALAPPDATA%` (or `~/.cache` outside Windows) instead of a machine-specific path.
