---
bump: patch
---

### Changed

- The exclusions reference states why `override` needs no go-ahead in `remove-comments` and `batch-simplify`: a named path or a resolved diff, safe mode on the whole-repository rung of `remove-comments`, repo mode's own confirmation in `batch-simplify`, and a report that names every lifted path.
