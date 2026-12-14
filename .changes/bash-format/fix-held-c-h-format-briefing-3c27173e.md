---
bump: patch
---

### Fixed

- **The manifest, README and `setup` describe the edit hook.** They said shfmt runs once per batch of
  tool calls; the `PostToolUse` hook runs after each `Write` or `Edit` of a `.sh` or `.bash` file.
  The plugin and `bash_format_enabled` descriptions, the README intro and options row, the `setup`
  skill and the eval graders and samples that quote it now say so.
