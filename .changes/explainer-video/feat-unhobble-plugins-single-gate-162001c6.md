---
bump: patch
---

### Changed

- Cap the `produce` Step 5 / Step 6 render-fix QC loop at max 2 retries (3 total render passes) before surfacing remaining frame defects to the caller.
