---
bump: patch
---

### Changed

- The reader contract no longer says a 400000-token window puts the auto-compact trigger at 40% of a 1M window: the window caps there and compaction runs a little before it. It also points at the default thresholds, since Claude Code 2.1.334 makes that window the `auto` default on many current 1M models (#20410).
