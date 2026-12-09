---
bump: patch
---

### Fixed

- Behavior-probe records last run before Claude Code 2.1.320 are marked expired, a record last run on 2.1.320 or later stays current until the expiry date, and the records file says an expired record is evidence of its own runs, not current behavior, until a live rerun of every case it lists refreshes it.
