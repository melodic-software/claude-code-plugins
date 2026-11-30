---
bump: patch
---

### Changed

- The babysit merge gate reads `merge.pin-hold`, `merge.diff-check.path-holds` and `merge.diff-check.high-path-floor` by the one hold-switch rule CI uses: only true is on and only false is off, so a value that is neither (which the schema rejects) is now off with a note, and an unreadable default-branch config leaves pin holds off. YAML's `True` and `TRUE` read as true.
- The pull-request skill's merge readiness check (`merge-readiness.sh`) reads `merge.verify-approval-lift` by the same rule.
