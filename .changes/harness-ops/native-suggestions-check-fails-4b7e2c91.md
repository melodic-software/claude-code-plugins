---
bump: minor
---

### Changed

- `/harness-ops:audit-native-overlap`'s self-check now fails (exit 1), instead of reporting an advisory, on a skill that carries a suggest sentence without `${user_config.native_suggestions}` and on a plugin carrying one whose `plugin.json` declares no `native_suggestions` option. Every marketplace plugin with a suggest sentence now declares it (native-references contract 4.0.0).
