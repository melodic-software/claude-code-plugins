---
bump: patch
---

### Changed

- Save-point `fill`, `amend` and `validate` share one implementation of file loading and move pointers, and read each handoff file fewer times.
