---
bump: major
---

### Changed

- **Breaking:** `/testing:fix-failing` reads the `verification` level before it launches `fix-until-green` and passes `finalVerify: false` under `light` (the default) and `off`, so the final verifier runs only under `standard` and `strict`; the per-round weakening check and the base re-run run at every level.

### Fixed

- `testing:green-fixer` and `testing:green-verifier` state their `maxTurns` limits and keep enough turns to return their structure.
