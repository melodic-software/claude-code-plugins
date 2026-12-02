---
bump: patch
---

### Changed

- The remote `actionlint-remote-lint` job runs only when the commit stages a workflow file under `.github/workflows/`; lefthook skips it otherwise, so a commit without such a file starts none of this plugin's entry scripts.
