---
bump: patch
---

### Fixed

- `source-control-babysit-merge`, `source-control-babysit-resolve-thread` and `source-control-review-threads` find their plugin folder through a symlink on macOS versions whose `readlink` has no `-f`, if `realpath` is present.
