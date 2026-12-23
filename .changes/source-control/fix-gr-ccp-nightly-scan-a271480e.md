---
bump: patch
---

### Changed

- An approval no longer carries over to a push that changes `.github/standards-sync-review-exempt.json`, the list of standards sync files that need no review.

### Fixed

- The commit and worktree references no longer say that a git line in a pre-compute block breaks a worktree session. Git reads stay in body calls because a failed pre-computed command keeps the skill from loading.
