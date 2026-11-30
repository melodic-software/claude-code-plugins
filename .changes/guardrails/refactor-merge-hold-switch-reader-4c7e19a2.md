---
bump: patch
---

### Changed

- The merge guard reads `merge.verify-approval-lift` by the hold-switch rule CI uses: only true is on and only false is off, and YAML's `True` and `TRUE` read as true.
