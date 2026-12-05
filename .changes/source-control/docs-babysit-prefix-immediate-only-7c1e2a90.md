---
bump: patch
---

### Fixed

- `babysit-prs` now states the required-checks prefix only for an immediate merge-gate `--merge` run; an arm or merge-queue enqueue takes no prefix, as its safety reference says.
