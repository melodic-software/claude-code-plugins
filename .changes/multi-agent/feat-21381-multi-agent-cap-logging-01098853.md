---
bump: patch
---

### Added

- Log explicit cap-binding lines when silent caps (`FETCH_CAP`, `SLICE_CAP`, `REQUEST_CAP`, `CLAIM_CAP` in `drift-audit.js` and `SLICE_CAP` in `registry-audit.js`) truncate items or characters, reporting the cap value and kept vs. cut counts without changing any cap limits.
