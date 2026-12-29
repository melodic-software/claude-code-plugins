---
bump: patch
---

### Changed

- The merge verdict gate recognizes a checks run that judged a draft by its skipped `CI Status` job, because drafts no longer start any checks. Before, it looked for a step of that job.
