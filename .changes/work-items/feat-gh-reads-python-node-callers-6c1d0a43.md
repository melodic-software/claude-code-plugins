---
bump: minor
---

### Changed

- The merge-risk failure report and the review-precision report run GitHub calls through one shared runner, which uses the shared GitHub read module (cool-down, conditional requests, call log) when `GHX_READ_WRAPPER` is `reads`; its cool-down stops them as a rate limit (exit 3).
