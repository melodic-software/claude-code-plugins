---
bump: minor
---

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.
- Marked `pre-commit-content` and `pre-push-content` as `unskippable: true` and extended `block-no-verify.sh` to block POSIX and PowerShell commands setting or exporting `SKIP_PLUGIN_GIT_HOOKS`.
