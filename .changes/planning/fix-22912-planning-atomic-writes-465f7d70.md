---
bump: patch
---

### Fixed

- Ledger syncs, ledger edits, Brief merges and `round.sh fmt` now retry while another program holds the file open, as page saves already did. A write that still fails leaves the file unchanged and no temp file beside it, and two writes at once no longer share a temp file name.
