---
bump: patch
---

### Changed

- **Zone lines with figures add a reassurance line when auto-compaction is on.** With `model_notices` on, a carrier whose verdict line holds `zone_line_data` percent or tokens, read against the auto-compact window, ends with one line saying context use alone is no reason to stop or trim the task, and that compacting or handing off stays a choice for the model and the person. A window size alone, auto-compaction off or unknown, or the operator-mode offer the person sends adds no line.
