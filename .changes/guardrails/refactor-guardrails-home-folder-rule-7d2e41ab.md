---
bump: patch
---

### Changed

- The git hooks `pre-commit-content` and `pre-push-content` find home folders with one Gitleaks rule, on every text file. A placeholder name such as `alice` or `user` now passes. The finding reads "home folder of one person".
- Both hooks need `gitleaks` on PATH and stop with the install link when it is missing. `setup check` lists it.
