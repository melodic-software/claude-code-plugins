---
bump: patch
---

### Fixed

- Corrected stale statements in tidy, batch-simplify, remove-comments, setup and audit-dead-code: batch-simplify now excludes the same agent and enforcement paths as tidy, scripts wired as hook commands outside the project settings files are now excluded too, and setup's check table now lists the WARN and UNKNOWN statuses.
