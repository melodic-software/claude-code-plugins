---
bump: patch
---

### Changed

- Bump `observer_analysis_model` default in `.claude-plugin/plugin.json` (and synced `README.md`) from `claude-opus-5-5` to `claude-opus-5-6`.
- Bump `MODEL_ID` in `scripts/harness/resume_eval.py` to `claude-opus-5-6` and add an optional `--model` CLI flag defaulting to `MODEL_ID` (covered in `test_resume_eval.py`).
