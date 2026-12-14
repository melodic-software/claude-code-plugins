---
bump: patch
---

### Fixed

- **The manifest, README and `setup` describe the edit hook.** They said Ruff runs once per batch of
  tool calls; the `PostToolUse` hook runs after each `Write` or `Edit` of a `.py` or `.pyi` file.
  The plugin and `python_format_enabled` descriptions, the README options row, the `setup` skill and
  the eval grader, prompt and sample that quote it now say so.
- **`setup apply`: the toggle line names both directions.** It said only "toggle off"; it now says to
  set `python_format_enabled` to `false` or `true` to turn the hook off or back on.
