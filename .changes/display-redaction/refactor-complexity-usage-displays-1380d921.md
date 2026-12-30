---
bump: patch
---

### Fixed

- An entry of `extra_patterns` with a closing bracket that has no opening one is skipped and counted like any other invalid pattern. Before, an entry such as `)x|` stopped the mod from loading, so nothing was masked.
