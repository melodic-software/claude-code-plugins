---
bump: patch
---

### Changed

- The remote `python-format-remote-format` and `python-format-remote-lint` jobs run only when the commit stages a `.py` or `.pyi` file; lefthook skips them otherwise, so a commit without such a file starts none of this plugin's entry scripts.
