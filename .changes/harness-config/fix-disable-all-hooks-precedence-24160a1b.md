---
bump: patch
---

### Fixed

- Resolve `disableAllHooks` by Claude Code v2.1.353 settings precedence (`managed` > `local` > `user` > `project`) in `audit-engine.sh` instead of treating `true` in any lower scope as disabling all hooks.
