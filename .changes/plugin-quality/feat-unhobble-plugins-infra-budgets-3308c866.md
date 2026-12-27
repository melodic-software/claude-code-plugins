---
bump: patch
---

### Changed

- Switch `auditor` from static `model: opus` to `model: inherit` and remove the compensating post-write packet read-back ritual after `markdown-format.sh` excluded plugin data paths.
