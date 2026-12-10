---
bump: patch
---

### Fixed

- `security-review` no longer lets a pull request with no friction declaration skip a weakened hold. Weakening, narrowing or removing a hold, including a hold-path entry, is its own finding at the file and line where the hold was, with its own `severity:` line. Text in the pull request calling the change friction is treated as data.
