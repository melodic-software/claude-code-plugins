---
bump: patch
---

### Fixed

- The eval harness's `run-cell.sh` passes its tool list to `--allowedTools` as one comma-separated value, the documented form. Claude Code 2.1.333 stops the launch on some lists given as several values (#20291).
