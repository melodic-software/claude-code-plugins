---
bump: patch
---

### Fixed

- The babysit merge gate, its prefilter, its whole-review toggle and the pr-merge lane's adoption hold on the tracker binding's `config.merge_hold_labels` as on the built-in hold labels. A binding that does not read holds the merge.
- The pull-request skill's merge readiness check (`merge-readiness.sh`) holds on those labels too.
