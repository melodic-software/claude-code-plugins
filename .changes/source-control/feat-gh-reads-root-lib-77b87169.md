---
bump: patch
---

### Changed

- The gh read seam (`lib/gh.sh`) and the read wrapper (`lib/gh-reads.sh`) are now generated from the repository's root `lib/`, so other plugins share one copy. Their stderr messages start `gh-reads:` instead of `source-control:`, and the cool-down message reads "rate limit cool-down" so callers that look for `rate limit` match it. `SOURCE_CONTROL_GH` and the state folder are unchanged.
