---
bump: patch
---

### Fixed

- `babysit-prs`: a merge no longer waits for a silent-revert canary run that cannot come. A canary workflow file that is missing on the default branch now counts as no canary even when GitHub still lists its old runs. A canary run that the merge did get still counts.
