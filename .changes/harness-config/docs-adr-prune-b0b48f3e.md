---
bump: patch
---

### Changed

- `/harness-config:audit-permission-state` says why it never writes a settings file: editing one would make a permission decision for you, so a `--fix` request does not change that.
