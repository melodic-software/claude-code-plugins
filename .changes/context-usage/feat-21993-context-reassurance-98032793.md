---
bump: patch
---

### Changed

- **Zone lines with figures add a reassurance line when auto-compaction is on.** With `model_notices` on, a carrier whose verdict line holds `zone_line_data` percent or tokens, read against the auto-compact window, ends with one line saying context use is no reason to stop or trim the task. A window size alone, or auto-compaction off or unknown, adds no line.
