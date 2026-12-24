---
bump: patch
---

### Changed

- `babysit-prs`: the risk score now holds an unattended merge as `limit-unreadable` when it cannot read a size limit: a count above 1000000000, or no `merge.diff-check.max-changed-lines` in the local babysit lane, which requires one. The reason names the setting and the fix, and the risk comment says that a separate pull request has to correct it. Before, it was reported as `lines-over` or `files-over` and the pull request could merge. A limit that is not a number already switched unattended merges off.
- `babysit-prs`: the reference files say when to raise `ATTEMPT_JOBS_VERSION`, that snapshot exit `1` can also mean missing pull requests, and three more GitHub behaviors the scripts work around.
