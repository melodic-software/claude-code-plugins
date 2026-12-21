---
bump: patch
---

### Fixed

- Decouple the `resume_eval.py` text-probe judge model from `--model` via a separate `--judge-model` CLI flag defaulting to `MODEL_ID` (used by grading and `cmd_calibrate`) so `--model` only changes the writer/reader under test.
- Record `"model": cfg.model` on each `resume_eval.py` graded row and emit mixed-model report warnings via `model_mismatch_warnings` in `scripts/harness/harness_telemetry.py` (covered in `test_resume_eval.py`).
