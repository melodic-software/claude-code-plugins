---
bump: patch
---

### Fixed

- The merge risk check reads a long single line, such as minified JSON or many `uses:` keys, in well under a second where it could take minutes.
- The merge risk check holds an over-long `retention-days` value with its reason instead of failing to read it.
