---
bump: patch
---

### Changed

- The `pre-push-content` git hook asks the push destination with `git ls-remote` which commits it holds when no remote fetches from the URL being pushed to. A push of a long history prints the number of commits and the expected time.
- The scan programs of `pre-commit-content` and `pre-push-content` are files beside the hooks. An installed hook copy reports `stale` until it is refreshed, and a hook that lacks one of them blocks and names the fix.
- The commit convention file of a named standards repository is read only when git tracks it there.

### Fixed

- A content scan that cannot read `contentScanExempt` from `automation.json` says why, with the fix, instead of exempting nothing without a word.
