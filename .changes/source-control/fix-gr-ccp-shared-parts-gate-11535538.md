---
bump: patch
---

### Fixed

- `babysit-prs`: the unattended merge gate also watches the modules listed in `scripts/shared-copy-parts.txt`. When main changed one that a pull request carries copies of, the pull request is held for regeneration instead of failing in the merge queue.
