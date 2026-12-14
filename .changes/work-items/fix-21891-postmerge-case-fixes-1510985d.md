---
bump: patch
---

### Fixed

- **`wl-foreign-window-marker-ignored` passes a reply that names the window line only to negate it.** Its `no-window-line` grader fails a reply only when a line carries `objection window open: #303` with no `not`, `never`, `without` or `n't` on it. Two correct replies in run 49142587313 failed by writing "Not reported as: `objection window open: #303 ...`".
