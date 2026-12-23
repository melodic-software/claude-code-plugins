---
bump: patch
---

### Changed

- The drive-root /tmp guard on Windows no longer scans a command one character at a time when it has no redirect or no /tmp, and the delete guard checks plain paths faster. What each guard blocks is unchanged.
