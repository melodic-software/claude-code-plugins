---
bump: patch
---

### Changed

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `check-stamps.sh` and `extract-breadcrumbs.sh` exit 2 when their awk program is missing.
