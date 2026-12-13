---
bump: patch
---


### Fixed

- The merge reference writes a merge-queue enqueue as an arm, `gh pr merge <N> -R <owner>/<repo> --auto --match-head-commit <sha>`.
- Merge readiness counts a cancelled check as pending while a newer run of its workflow is in flight on the same head, and lists other cancelled checks apart from failing ones.
