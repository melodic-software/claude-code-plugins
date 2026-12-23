---
bump: patch
---

### Changed

- The pull-request scripts share helpers instead of repeating code, and `monitor-poll.sh` and `push-branch.sh` skip GitHub and git remote reads whose answer they already have.
