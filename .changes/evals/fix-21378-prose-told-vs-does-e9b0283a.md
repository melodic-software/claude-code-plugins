---
bump: patch
---

### Fixed

- `plugin-eval`'s decision run no longer has the tested model judge itself: when the model under test resolves to the model `--judge-model opus` names, the run uses a different, calibrated `--judge-model`.
