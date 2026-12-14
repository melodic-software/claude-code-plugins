---
bump: minor
---

### Added

- `batch-simplify` runs a generated-code residue step after each group's simplifier, whichever ran; a fix that changes behavior is deferred for a human decision and never applied.
- `batch-simplify repo <path>` is the documented route for cleaning a whole file or directory of AI-written code, with its inventory confirmed before any group runs.

### Changed

- The `batch-simplify` description prefers the bundled `simplify` skill for one diff or function and claims whole-file cleanup of AI-written code.
- The `batch-simplify` report lists what is left for the user under the heading `Deferred items remaining (user decides)`, each item with its ground.
- `tidy-diff`'s generated-code residue pass, which `batch-simplify` now also runs, proposes removing a log line that tells an operator nothing, and sends a test weakened to pass to `/testing:fix-failing` (if enabled).
- The `batch-simplify` report lists comment and test residue it found but did not edit, with the skill that owns each, and the repository-mode confirmation states whether the run opens a branch and PR or stays `in-place`.
