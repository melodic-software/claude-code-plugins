---
bump: patch
---

### Changed

- Dropped the redundant same-vendor degraded second verifier arm and third self-reconciliation pass in `docpage-digest-batch.js`, updated `verify-batch-page.py` to accept single-arm verification when arm B is absent, and added deterministic wall-clock pacing context.
