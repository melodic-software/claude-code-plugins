---
bump: patch
---

### Fixed

- The setup skill now says correctly where the formatter adapter looks for Ruff: a `ruff` binary in an untracked `.venv` from the file's directory up to the repository root, or `ruff` on `PATH`.
