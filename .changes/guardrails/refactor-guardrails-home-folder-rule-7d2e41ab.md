---
bump: major
---

### Changed

- The git hooks `pre-commit-content` and `pre-push-content` find home folders with one Gitleaks rule, on every text file. A placeholder name such as `alice` or `user` now passes. The finding reads "home folder of one person".
- **Breaking:** before you update, install `gitleaks` where these two hooks are installed. They now stop a commit or push that adds text when it is missing, and name the install page. `setup check` and a notice at session start list it.
