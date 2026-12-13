---
bump: patch
---

### Fixed

- **The plugin description, the `python_format_enabled` option, the README and the `setup` skill describe the edit hook.** They still said the hook runs once per batch of tool calls; it runs after each `Write` or `Edit` of a `.py` or `.pyi` file. The setup eval criteria and samples use the same wording.
- **`setup apply`: the toggle line names both directions.** It read "toggle off: set `python_format_enabled` to `false`", which could be taken as the fix for a hook that is already off; it now says to set `false` or `true` to turn the hook off or back on.
