---
bump: patch
---

### Changed

- The pre-commit `comment-lint` entry creates its decision-record folders with one `mkdir` instead of one per record, so a commit in a repository with about 100 ADRs no longer spends over 2 seconds on Windows before the judge runs.
