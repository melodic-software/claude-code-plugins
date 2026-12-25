---
bump: patch
---

### Fixed

- Resolve `disableAllHooks` by Claude Code v2.1.353 settings precedence (`managed` > `local` > `user` > `project`) in `audit-engine.sh` instead of treating `true` in any lower scope as disabling all hooks. On an older or unreadable CLI version, `true` in either the user or the project scope still counts unless the local or managed scope overrides it.
