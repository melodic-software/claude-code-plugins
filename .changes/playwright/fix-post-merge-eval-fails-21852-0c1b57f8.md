---
bump: patch
---

### Fixed

- **`demo-video`: the `verification: skipped (<level>)` line goes in the report at `light` and `off` even when the secrets check does not pass.** A stopped run now reports the skip as well as the failed secrets check.
