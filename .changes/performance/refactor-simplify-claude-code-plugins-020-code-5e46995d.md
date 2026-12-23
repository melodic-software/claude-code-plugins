---
bump: patch
---

### Changed

- Simplify the performance harness scripts by sharing their percentile, path-reporting and tool-tally code; a concurrent `ab.sh` run now starts one process fewer per throttle check.
