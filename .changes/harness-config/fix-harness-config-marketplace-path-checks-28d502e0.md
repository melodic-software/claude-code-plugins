---
bump: patch
---

### Fixed

- Hardening: the `audit` scripts `check-plugin-drift.sh` and `check-hook-coverage.sh` check only local marketplace and plugin folders. A folder the audited settings or a marketplace catalog writes as a network path is reported as not checked: the drift report skips that marketplace, and the hook inventory lists its plugins as `NOT-CHECKED` and is partial.
