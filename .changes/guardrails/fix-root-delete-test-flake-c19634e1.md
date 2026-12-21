---
bump: patch
---

### Fixed

- Eliminate quadratic UTF-8 character slicing in `block-root-delete-target`'s `rdt_scan_substitutions` by returning early when a command has no `$(`, backtick, or `<<` and skipping runs of ordinary characters inside the scanner loop.
