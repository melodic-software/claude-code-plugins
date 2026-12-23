---
bump: minor
---

### Changed

- The `/work-items:work` session may watch its pull request and fix it itself, in the item's worktree. It still hands the work to a strong-tier agent when it runs below that tier, and may do so when other items wait on it or a fresh context helps. Every check, review and push rule stays.
- The fix step of `/work-items:work` now points to the rule in `reference/tracker-seam.md` that decides which pull request an unrelated fix goes in.
