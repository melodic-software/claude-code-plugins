---
bump: patch
---

### Fixed

- `/harness-ops:plugins` audit runs create their scratch directory under `/tmp` when neither `TMPDIR` nor `TEMP` is set, instead of in the working directory, where a run from a repository checkout left `plugins-audit.*` for other checks to trip on.
