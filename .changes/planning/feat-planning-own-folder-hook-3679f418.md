---
bump: minor
---

### Added

- Own-folder gate hook: a `PreToolUse` hook on Bash, Glob and Grep denies a call aimed at the
  plugin's own folder and points the agent at Read, while the plugin's scripts still run through
  `bash`, `sh`, `node` or `python3`. The `own_folder_gate_enabled` option, or the same key in
  `docs/conventions/planning.yaml`, turns it off.
