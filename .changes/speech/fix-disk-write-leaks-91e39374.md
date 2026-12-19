---
bump: patch
---

### Fixed

- `pydeps`: an install removes sibling hash-keyed Python sets unused for 7 days (a set a running session still marks as used is kept), and pip runs with `--no-cache-dir`.
