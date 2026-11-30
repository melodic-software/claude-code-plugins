---
bump: patch
---

### Fixed

- The generated options table puts bare placeholders such as `<path>` in code spans and escapes `$`, so they show when the README renders instead of being read as raw HTML or math.
