---
bump: patch
---

### Fixed

- `/corrections:codify reviews` now picks the review-criteria file for an `automated-review` lesson by the enforcement ladder's order, checking the checkout, and names that file in the proposal.
- The `codify-reviews-single-pr-no-threshold` eval's `labeled-one-pr` grader accepts "one distinct PR", and its `awaits-approval` grader no longer passes "nothing to approve".
