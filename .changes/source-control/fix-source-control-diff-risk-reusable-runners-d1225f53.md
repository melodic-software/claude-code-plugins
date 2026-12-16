---
bump: patch
---

### Fixed

- The merge risk check reads a runner a reusable workflow is given through a runner-named `with:` input, including one named by a matrix or input expression or written as a block scalar, a `labels:` list wrapped over several lines, and a `group:` or `labels:` value written on the line after its key.
