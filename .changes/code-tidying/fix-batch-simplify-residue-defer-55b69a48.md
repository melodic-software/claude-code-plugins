---
bump: patch
---

### Fixed

- `batch-simplify`'s residue step renames a private generic name when every use of it is in the group, instead of leaving it for the user, and reports a comment finding without editing it.
- A request in words to clean one file or a small path gets `in-place` recommended at the repository-mode confirmation where `in-place` can run, and the README lists every way that mode starts.
