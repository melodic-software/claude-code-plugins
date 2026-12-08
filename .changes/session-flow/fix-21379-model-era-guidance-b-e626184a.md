---
bump: patch
---

### Fixed

- `/session-flow:orchestrate` shifts toward delegation only in a `heavy` or `unknown` zone.
- The workflow continuation router treats an absent or `unknown` zone as unmeasured room and routes on response quality alone, never on the model's own window estimate.
- The running-retro observer records an analysis run that times out or cannot start as an `analysis_runs` entry (`failed`, `timeout_secs`).
