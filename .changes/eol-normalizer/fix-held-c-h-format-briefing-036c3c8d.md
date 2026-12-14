---
bump: patch
---

### Fixed

- **The plugin description names the edit hook.** It said line endings are normalized once per
  batch of tool calls; the `PostToolUse` hook normalizes each file a `Write`, `Edit` or `MultiEdit`
  wrote. The hook's own description now names `MultiEdit` too.
