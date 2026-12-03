---
bump: patch
---

### Changed

- `/planning:interview` returns to its single-file layout and topic claim from before #20417: that split's post-merge evals failed cases with no earlier score, which the eval loss rule counts as a loss. The split comes back in one PR with its fixes, measured before merge.
