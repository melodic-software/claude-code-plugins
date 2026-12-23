---
bump: patch
---

### Changed

- `/session-flow:go-with-recommendations` keeps a recommendation that was verified earlier in the same session and whose evidence has not changed, and a judgment call that is not consequential, and checks only the others. It no longer asks `/discipline:do-your-research` for the `full` depth, so the check follows the configured verification level.
