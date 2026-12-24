---
bump: major
---

### Changed

- **Breaking on Windows only:** every skill needs Python 3.12 or later there. Other systems keep 3.9. An older Python on Windows looks for programs in the working directory first, so a `git` or tool program in the audited repository could run in place of the one on `PATH`; this closes that gap. Migration: install a current Python from https://www.python.org/downloads/. When `python3`, `python` and `py -3` are all too old, the skills stop and say so.
