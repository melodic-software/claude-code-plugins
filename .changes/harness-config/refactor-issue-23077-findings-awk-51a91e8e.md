---
bump: patch
---

### Changed

- Share review-findings cell escaping, YAML scalar quoting, and repo-root stripping through `lib/review-findings-emit.awk` and pin all five emitters to one shared case table (`#23077`).
