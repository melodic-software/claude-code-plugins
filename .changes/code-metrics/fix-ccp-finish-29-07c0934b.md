---
bump: patch
---

### Changed

- The suppression audit accepts a path that starts with a dash after `--` and reads inline YAML lists and bracketed globs in TOML arrays; an invalid value under a quoted dotted key is dropped with a warning; the coverage audit resolves its scope once.
