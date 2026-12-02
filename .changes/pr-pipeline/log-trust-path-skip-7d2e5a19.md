---
bump: patch
---

### Changed

- ci-status (`pr-require-checks.yml`) logs each trust-path hold that `merge.diff-check.path-holds` turned off: the agent App trust-path hold now prints that it reads nothing, and an exempt author's pass says path holds are off instead of "no trust-gate path changed".
