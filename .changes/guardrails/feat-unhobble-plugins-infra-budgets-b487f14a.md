---
bump: patch
---

### Changed

- Fold `block-foreground-wait.sh` into the main `Bash|PowerShell` `run-guards.sh` `PreToolUse` row and narrow the standalone row to `Monitor`, removing one extra shell spawn on every `Bash` call.
