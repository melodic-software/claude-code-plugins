---
bump: patch
---

### Fixed

- `pull-request` readiness Gate 5 reads the cooldown's elapsed time as `seconds_since` from a GitHub read of the newest check-run completion, commit status, review or comment, instead of estimating it; a failed read reports `last_activity=unknown` and leaves the gate not met.
