---
bump: minor
---

### Added

- `plugin-eval`: add offline `recalibrate-judge.py` and `judge-promotion-hook.sh` to detect `standards/components/model-routing/catalog.json` judge promotions and verify holdout Cohen's kappa, sensitivity, specificity, and agreement without live model calls (#22161).

### Changed

- `evals`: migrate `plugins/evals/` Python scripts and test helpers from `os.path` and `glob.glob` to `pathlib.Path`, remove the `TID` exemption covering `plugins/evals/**`, and narrow `[lint.per-file-ignores]` in `ruff.toml` (#22161).
