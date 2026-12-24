---
bump: patch
---

### Changed

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `hook-failure-audit.sh` says that it did not run when its jq program is missing.
