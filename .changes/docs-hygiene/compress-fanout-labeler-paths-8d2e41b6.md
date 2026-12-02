---
bump: patch
---

### Fixed

- `compress` batch fan-out passes the semantic-diff labeler the original as a snapshot file path instead of `git show` output, since the read-only labeler has no shell.
