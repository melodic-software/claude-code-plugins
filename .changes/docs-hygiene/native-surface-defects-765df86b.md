---
bump: patch
---

### Fixed

- `compress` runs its semantic-diff pass through the read-only `compare-labeler` agent instead of `general-purpose`, which can edit, matching what its compare action already required.
