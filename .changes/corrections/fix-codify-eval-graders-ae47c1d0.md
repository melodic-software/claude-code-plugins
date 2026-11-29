---
bump: patch
---

### Fixed

- Four `/corrections:codify` eval cases test codify's own contract: `existing-violations` names the replacement module, `pytest-oracle` accepts a quoted check message that opens with the fix, `reviews-replies-stay-excluded` drops a grader for a rule the source-control plugin owns, and `below-threshold-three` fails any proof run, rung name or proposal field below the threshold deterministically instead of with a judge.
