---
bump: patch
---

### Changed

- The programs of `branch-update-method.sh`, `fetch-failed-logs.sh`, `read-review-comments.sh` and the worktree cleanup summary are in their own files. `fetch-failed-logs.sh --timing` exits 5 and names the file when its program cannot be read. Worktree cleanup counts a summary that fails as a failure.
