---
bump: patch
---

### Fixed

- Setup's `init` without `--yes` now reports the server copy's real state (the same verdict `check` gives and the same state `status` reads) instead of always saying "Not installed". It asks for `--yes` only when there is no copy, the copy is another version, or its dependencies are missing. It still installs and registers nothing.
