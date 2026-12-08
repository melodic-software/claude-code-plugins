---
bump: patch
---

### Fixed

- `/architecture:map-dependencies` resolves `architecture_dir` by the settings reference's "Resolution order, per key", as the other `map-*` skills do, so an interactive run infers and asks once instead of stopping when no directory is declared.
