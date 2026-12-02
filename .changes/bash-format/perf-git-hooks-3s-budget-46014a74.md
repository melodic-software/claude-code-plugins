---
bump: patch
---

### Changed

- The remote `bash-format-remote-format` and `bash-format-remote-lint` jobs run only when the commit stages a `.sh` or `.bash` file; lefthook skips them otherwise, so a commit without such a file starts none of this plugin's entry scripts.
