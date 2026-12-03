---
bump: patch
---

### Changed

- ci-status (`pr-require-checks.yml`) logs each trust-path hold that `merge.diff-check.path-holds` turned off: the agent App trust-path hold now prints that it reads nothing, and an exempt author's pass says path holds are off instead of "no trust-gate path changed".
- With `merge.diff-check.path-holds` off, an exempt author other than Dependabot whose file listing is shorter than its change is no longer held for a person; ci-status logs the skip. Dependabot's trust-path hold stays.
