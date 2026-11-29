---
bump: patch
---

### Fixed

- Four `/corrections:codify` eval cases test codify's own contract: `existing-violations` names the replacement module, `pytest-oracle` accepts a quoted check message that says what to do instead, `reviews-replies-stay-excluded` drops a grader for a rule the source-control plugin owns, and `below-threshold-three` checks for a proof run and a proposal deterministically instead of with a judge.
