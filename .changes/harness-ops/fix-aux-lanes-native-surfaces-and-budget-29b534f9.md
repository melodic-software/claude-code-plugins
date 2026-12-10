---
bump: patch
---

### Fixed

- Detect Bun AOT (`BUNAOT01`) native binaries cleanly in `inventory.py` and skip JS regex literals in `_match_close` and `_split_args` so quantifier braces do not crash built-in agent extraction.
