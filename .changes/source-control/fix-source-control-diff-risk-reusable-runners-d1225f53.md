---
bump: patch
---

### Fixed

- The merge risk check reads a runner a reusable workflow is given through a runner-named `with:` input or one the called workflow's `runs-on` reads, read from its base text when the pull request leaves a local called workflow alone and counted whatever its name when that text cannot be read, including one named by a matrix or input expression or written as a block scalar or an escaped double-quoted string, an input default written as a block scalar, a `labels:` list wrapped over several lines, and a `group:` or `labels:` value written on the line after its key.
