---
bump: patch
---

### Fixed

- The merge risk check reads a long single line, such as minified JSON or many `uses:` keys, in linear time.
