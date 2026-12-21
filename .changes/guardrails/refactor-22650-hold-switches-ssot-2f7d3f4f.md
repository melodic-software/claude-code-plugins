---
bump: patch
---

### Changed

- Shared `merge-readiness.sh` synced where this plugin carries it: derive `MG_VERIFY_APPROVAL_LIFT_DEFAULT` (and `babysit_merge_policy_types.HOLD_SWITCHES` in `source-control`) from `docs/conventions/pr-pipeline/pr-pipeline.schema.json` via `scripts/sync-hold-floor.py` with unchanged defaults (#22650).
