---
bump: minor
---

### Changed

- The `/work-items:work` session may watch its pull request and fix it itself, in the item's worktree. It still hands the work to a strong-tier agent when it runs below that tier, and may do so when other items wait on it or a fresh context helps. Every check, review and push rule stays.
- `/work-items:work` now says at its fix step that an unrelated fix in a file the pull request does not touch goes in its own small pull request. The rule itself is not new.
