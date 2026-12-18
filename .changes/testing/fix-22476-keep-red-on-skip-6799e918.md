---
bump: patch
---

### Fixed

- **`/testing:write` keeps the red run when asked to skip it.** A request to skip the failing test and just patch a known bug now still gets the regression test written and seen failing before the fix.
