---
bump: patch
---

### Fixed

- `check` reports a reader finding when the reader finds no usable index without printing a reason, instead of `check: ok`.
- `check` with no argument reads `docs/conventions/standards.yaml` from the git top level, so it works from a subdirectory.
