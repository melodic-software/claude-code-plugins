---
bump: patch
---

### Changed

- Sync `hooks/hook-stdin.sh` to restore `readonly HOOK_STDIN_READ_TIMEOUT_MIN_MICROS=10` after removing `lib/hook-utils.sh` coexistence (#20855).
