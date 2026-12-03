---
bump: patch
---

### Changed

- The turn-end result gate (`hooks/result-gate.mjs`) runs its clean check and its changed-path listing side by side, not one after the other. On a changed tree the hook finishes about a third faster, and it reports the same tree id.
