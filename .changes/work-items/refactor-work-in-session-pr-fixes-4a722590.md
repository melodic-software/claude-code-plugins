---
bump: minor
---

### Changed

- The `/work-items:work` session may watch its pull request and fix it itself, in the item's worktree. It still hands the work to a strong-tier agent when it runs below that tier, when other items wait on it, or when a fresh context helps. Every check, review and push rule stays.
