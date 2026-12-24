---
bump: patch
---

### Changed

- The `audit` discovery script counts each server once when directory names contain spaces, keeps bracketed directory names literal, lists each file once when a path contains a newline, and starts fewer processes on repositories with many source files.
