---
bump: patch
---

### Fixed

- `block-root-delete-target` now binds `D=/path; rm -rf "$D/docs"` when the assigned path holds a folder named like a shell keyword, such as `x-eval-y` or `x-set-y`, and judges the delete or move the way it judges a plain path. Before, the keyword stopped the variable from binding and the hook let the delete through without a prompt.
