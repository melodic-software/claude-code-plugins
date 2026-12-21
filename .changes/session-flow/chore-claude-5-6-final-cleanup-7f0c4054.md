---
bump: patch
---

### Fixed

- Record `judge_model` and per-reader `reader_model` on each `resume_eval.py` graded row and emit `judge_model` and per-reader `reader_model` mismatch warnings in `resume_eval.py report` via `harness_telemetry.py` without false warnings on consistent mixed-reader runs.
