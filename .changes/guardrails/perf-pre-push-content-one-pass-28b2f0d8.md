---
bump: patch
---

### Changed

- `pre-push-content` scans every non-merge commit of a push in one pass instead of one scan per commit, so a 50-commit push of 1,000-line files drops from about 5.5 s to about 1.8 s; it still judges each commit's own added lines, names the commit that adds each finding, and scans merges against every parent as before.
