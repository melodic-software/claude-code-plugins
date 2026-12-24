---
bump: patch
---

### Changed

- `cleanup.sh` and `lock-updates.sh` stop with the name of the variable when `LOCALAPPDATA`, `APPDATA`, `USERDOMAIN` or `USERNAME` is empty, not only when it is unset. `cleanup.sh` runs each command without `eval`, so a path that holds a quote works, and `--dry-run` prints paths without quotes.
