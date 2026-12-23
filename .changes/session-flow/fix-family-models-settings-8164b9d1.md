---
bump: minor
---

### Changed

- `observer_analysis_model` now defaults to `opus`, a family name, so the catch-up analysis follows each new Opus release. Today that is the same model as before. Set a full model ID to stay on one version.
- Each run in the observer's status file and usage log also stores `model_ids`, the exact models that answered.
- `resume_eval.py` has no default model. `run` needs `--model` and `--judge-model`, `calibrate` needs `--judge-model`, and each takes only a full model ID.
