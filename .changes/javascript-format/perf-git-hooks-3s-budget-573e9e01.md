---
bump: patch
---

### Changed

- The remote `javascript-format-remote-format` and `javascript-format-remote-lint` jobs run only when the commit stages a file Biome checks; lefthook skips them otherwise, so a commit without such a file starts none of this plugin's entry scripts.
