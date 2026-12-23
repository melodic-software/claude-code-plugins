---
bump: patch
---

### Changed

- Skip the governing-config lookup on commits, where only `--resolve` uses its result, so the pre-commit check starts fewer processes per staged file.
