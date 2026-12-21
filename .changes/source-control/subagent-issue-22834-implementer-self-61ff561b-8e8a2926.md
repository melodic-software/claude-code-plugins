---
bump: patch
---

### Changed

- `babysit-prs` merge policy (`babysit_merge_policy_*.py`) delegates lifters, carry, cost-decision, net-change, exemption, and refs verdicts to the bundled `merge-holds.mjs` CLI (`eval` subcommand, synced from `.github/scripts/pr-merge/merge-holds.mjs`) instead of maintaining a parallel Python port (#22834).
