---
bump: minor
---

### Changed

- `/harness-ops:known-issues check-all` reads GitHub through the shared gh seam (`lib/gh.sh`): with `SOURCE_CONTROL_GH=reads` each lookup is logged, conditional and held by the machine-wide rate-limit cool-down, and a held lookup (exit 75) stops the run with every remaining row marked `RATE_LIMITED`, as a rate-limit answer already did. Unset, it runs plain `gh` as before.
