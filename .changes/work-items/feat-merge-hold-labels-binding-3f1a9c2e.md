---
bump: minor
---

### Added

- The tracker binding takes `config.merge_hold_labels`, pull request labels that ci-status and the merge queue hold in addition to the built-in `do-not-merge`, `pr-verify-failed` and `security: outside-actor`, which always hold. The arm, the babysit gate and the local merge guard still read only the built-in three.
