---
bump: patch
---

### Changed

- The git hooks `pre-commit-content` and `pre-push-content` find home folders with one Gitleaks rule, on every text file. A placeholder name such as `alice` or `user` now passes. The finding reads "home folder of one person".
- These two hooks stop when `gitleaks` is not on PATH and a text has to be checked for home folders, because nothing else reads the rule.
