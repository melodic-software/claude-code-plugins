---
bump: patch
---

### Changed

- The `pre-commit-content` and `pre-push-content` git hooks judge machine-specific paths for all files in one batch instead of one full path scan per file over 32 KB or holding non-ASCII text, so a push of 100 new 1,000-line files drops from about 4.3 s to about 0.9 s and a 675-file push from about 4.1 s to about 1.9 s; each file keeps the same findings.
