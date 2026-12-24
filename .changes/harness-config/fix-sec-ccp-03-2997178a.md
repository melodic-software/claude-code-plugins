---
bump: patch
---

### Changed

- The permission grant check reports a settings file whose `permissions.allow` is not a list as not read, and `--check` and `--strict` exit 2 for it.
