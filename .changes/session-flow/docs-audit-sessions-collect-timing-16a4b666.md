---
bump: patch
---

### Changed

- `/session-flow:audit-sessions` now runs any collect that may be a full re-read in the background, and gives measured times for one over 4 sources (about 20 minutes, 15 to 27 s per GB) and for an incremental run (43 s) in place of the stale 70 s and under-a-second figures.
