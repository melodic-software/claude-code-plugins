---
bump: patch
---

### Changed

- The remote `go-format-remote-format` job runs only when the commit stages a `.go` file; lefthook skips it otherwise, so a commit without such a file starts none of this plugin's entry scripts.
