---
bump: patch
---

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the convention's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.
