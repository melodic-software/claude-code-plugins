---
bump: patch
---

### Fixed

- The mod and its tests import sibling modules by their `.js` path, so `claude plugin validate --strict` passes without TS5097 errors.
