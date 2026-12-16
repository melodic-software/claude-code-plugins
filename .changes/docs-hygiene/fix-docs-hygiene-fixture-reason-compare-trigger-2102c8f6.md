---
bump: patch
---

### Fixed

- **compress names the skip reason for each target that target validation skips.** A directory run prints `<path>: skipped (reason=<reason>)`, so each eval-case file gate 5 skips reads `reason=fixture`.
- **compress loads before a before/after compression check.** The description says to load it before comparing a compressed doc to its original, so the `compare` action runs instead of a hand-made diff.
