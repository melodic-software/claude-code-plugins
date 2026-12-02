---
bump: patch
---

### Fixed

- `/harness-ops:inventory` and `/harness-ops:audit-skill-visibility` name their conditioned spokes by their full skill-folder path, so they are read from each skill's own `reference/` folder instead of a `reference/` folder under the plugin root, which does not exist.
