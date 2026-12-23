---
bump: patch
---

### Changed

- The settings reader no longer ends a YAML line at a Unicode line separator, so text after one inside a comment stays a comment.
