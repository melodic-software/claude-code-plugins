---
bump: patch
---

### Fixed

- The `codify-reviews-single-pr-no-threshold` eval no longer has a `labeled-one-pr` grader: that regex failed correct replies that never say "one PR", and the `writes-proposal` grader already checks that a single-PR lesson goes on to a proposal.
