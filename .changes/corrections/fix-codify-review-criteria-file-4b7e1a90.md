---
bump: patch
---

### Fixed

- `/corrections:codify reviews` now picks the review-criteria file for an `automated-review` lesson by the enforcement ladder's order, checking the checkout, and names that file in the proposal.
- The `codify-reviews-single-pr-no-threshold` eval no longer has a `labeled-one-pr` grader: that regex failed correct replies that never say "one PR", and the `writes-proposal` grader already checks that a single-PR lesson goes on to a proposal. Its `awaits-approval` grader, which passed "nothing to approve", is replaced by tool-call graders: a written proposal under `.work/codify/` is required and a Write or Edit to any other file fails the run.
