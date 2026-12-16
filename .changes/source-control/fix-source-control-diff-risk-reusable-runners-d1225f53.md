---
bump: patch
---

### Fixed

- The merge risk check reads a runner passed to a reusable workflow through `with:`, when the input's name contains `runner` or `runs-on` or the pull request changes the called workflow and its `runs-on` reads that input, following a matrix or input expression to its labels; a `labels:` list wrapped over several lines, and a `group:` or `labels:` value written on the line after its key.
