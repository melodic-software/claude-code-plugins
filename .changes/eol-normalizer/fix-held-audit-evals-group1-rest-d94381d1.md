---
bump: patch
---

### Fixed

- **`setup apply`: the toggle line names both directions.** It said "toggle off: set
  `eol_normalizer_enabled` to `true`", which leaves the hook on. It now says to set it to `false` or
  `true` to turn the hook off or back on.
- **`setup check` describes the edit hook.** It said the hook runs once per batch of tool calls; it
  runs after each `Write`, `Edit` or `MultiEdit` and reads the written file's path with `jq`.
