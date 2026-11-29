---
bump: patch
---

### Changed

- `run-validity.py` names on the `verdict: INVALID` line how many runs that never started or had no sandbox each cause accounts for (0 turns, read-only file system, sandbox start, all Bash calls failed), counting each run under one cause, so a CI log shows which cause voided a dispatch without its traces.
