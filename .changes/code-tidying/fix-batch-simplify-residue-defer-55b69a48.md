---
bump: patch
---

### Fixed

- `batch-simplify`'s residue step leaves for the user only the fixes that change behavior or a public signature; it fixes the rest, such as a generic private name, when every site is in the group.
- A request in words to clean one file or a small path gets `in-place` recommended at the repository-mode confirmation, and the README lists every way that mode starts.
