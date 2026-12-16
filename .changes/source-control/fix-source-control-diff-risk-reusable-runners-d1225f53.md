---
bump: patch
---

### Fixed

- The merge risk check reads a runner passed to a reusable workflow through `with:`, a `labels:` list wrapped over several lines, and a `group:` or `labels:` value written on the line after its key.
