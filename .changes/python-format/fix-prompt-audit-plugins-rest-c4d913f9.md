---
bump: patch
---

### Fixed

- **The plugin description, the `python_format_enabled` option and the README describe the edit hook.** They still said the hook runs once per batch of tool calls; it runs after each `Write` or `Edit` of a `.py` or `.pyi` file.
