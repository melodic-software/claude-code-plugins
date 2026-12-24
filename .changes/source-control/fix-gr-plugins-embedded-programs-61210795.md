---
bump: patch
---

### Changed

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.
- `verify-gate.sh` records a failure when it cannot list the failing tests.
