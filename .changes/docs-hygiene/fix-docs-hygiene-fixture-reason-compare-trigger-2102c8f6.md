---
bump: patch
---

### Fixed

- **compress names the skip reason for each target that target validation skips.** A directory run prints `<path>: skipped (reason=<reason>)`, so each eval-case file gate 5 skips reads `reason=fixture`.
- **compress loads before a before/after compression check.** The description says to load it before comparing a compressed doc to its original, so the `compare` action runs instead of a hand-made diff.
- **audit-encapsulation loads before a skill's internal files move.** Its description now says to load it to ask what depends on a skill's or plugin's internals before moving them.
