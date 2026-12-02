---
bump: patch
---

### Changed

- `/improvement:find` gives its current reasons for never searching the plugin directory (a sandbox can deny the search, and an abandoned recursive search can leave an orphaned `grep` process on Windows) in place of an issue link. No behavior change.
