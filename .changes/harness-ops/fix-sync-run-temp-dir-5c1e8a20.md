---
bump: patch
---

### Fixed

- `/harness-ops:plugins` audit runs no longer create their scratch directory in the working directory when `TMPDIR` and `TEMP` are unset. They fall back to `TMP`, then to the system temp directory (a native path on Windows), so a run from a repository checkout no longer leaves `plugins-audit.*` behind for other checks to trip on.
