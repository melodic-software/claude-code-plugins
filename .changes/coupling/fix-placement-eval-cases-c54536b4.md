---
bump: patch
---

### Fixed

- `/coupling:reduce` applies a named constant for a repeated literal even when several files hold it, within the hard cap on files. Some runs read the cross-file rule as forbidding it and applied nothing. Moving a boundary across files still waits for you, and the README now says both.
