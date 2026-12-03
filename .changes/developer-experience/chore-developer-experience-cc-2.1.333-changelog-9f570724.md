---
bump: patch
---

### Fixed

- The eval harness's `run-cell.sh` passes its tool list to `--allowedTools` as one comma-separated value, the documented form, and stops with exit 2 when a tool rule holds a comma, which would split it. Claude Code 2.1.333 stops the launch on some lists given as several values.
