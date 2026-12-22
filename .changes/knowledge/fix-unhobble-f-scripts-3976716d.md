---
bump: minor
---

### Changed

- `workflows/docpage-digest-batch.js` takes a `verification` argument. At `light` or `off` it skips verifier A, keeps the pin and gate checks, and marks each page `verifierSkipped`; absent, `standard` and `strict` still run verifier A. `verify-batch-page.py` then reports such a page as `unverified: verification: skipped (<level>)`.
- `video-digest` no longer needs a second read of the promoted frames: the outcome check, `finalize-vision.js` and the repair and rebuild scripts work without `quality-audit.json`. An existing audit must still be valid.
