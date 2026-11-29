---
bump: patch
---

### Fixed

- The "Fail a change that loosens a check" criterion counts a deleted or rewritten test as deleted even when a replacement lands with it, unless the change shows the replacement catches what the old test caught; for a test of a secret scanner, credential handling, a security control or a guard, that showing is a base and head mutation table the `## Loosened checks` section holds inline, and a missing or only-linked table counts as none.
