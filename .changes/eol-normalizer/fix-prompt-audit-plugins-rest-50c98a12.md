---
bump: patch
---

### Fixed

- **The plugin description and the `setup` skill describe the edit hook.** They still said the hook runs once per batch of tool calls; it runs after each `Write`, `Edit` or `MultiEdit` and reads the written file's path with `jq`.
- **`setup apply`: the toggle line names both directions.** It now says to set `eol_normalizer_enabled` to `false` or `true` to turn the hook off or back on.
