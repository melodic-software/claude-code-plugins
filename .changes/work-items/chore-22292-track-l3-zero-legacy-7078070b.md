---
bump: patch
---

### Changed

- Derive CI mode `code-review` venue deterministically from `automation.json`, `.github/workflows/*.yml`, and `docs/conventions/source-control.yaml` instead of a runner-written `review-venue.txt`, preserving the local-review fail-safe (`#21623`), and scrub remaining Wave 1-2 identifiers across skills, fixtures, and evals (`#22292`).
