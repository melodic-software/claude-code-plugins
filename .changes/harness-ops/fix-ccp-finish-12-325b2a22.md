---
bump: patch
---

### Changed

- `lanes consume-restarts print-schedule` prints a cron line only for an interval cron can express and names a timer otherwise, `audit-install-state`, `audit-native-overlap` and `audit-mod-posture` report files they cannot read instead of stopping or missing them, `known-issues` keeps its fallback data under `CLAUDE_CONFIG_DIR` and its `stats` counts an issue as stale only after more than 7 days, and the lane scripts handle Windows line endings and a failed `gh` login lookup.
