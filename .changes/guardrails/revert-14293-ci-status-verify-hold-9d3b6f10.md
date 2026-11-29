---
bump: patch
---

### Fixed

- The merge guard no longer reads CI Status's pr-verify hold, which is backed out with #20019: a CI Status failure reads `not-ready` again.
