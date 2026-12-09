---
bump: none
---

- No release: stop running `chmod +x` on tracked scripts inside `backfill-capability-tier-labels.test.sh` and `evaluate-schedule-precondition.test.sh` so parallel `git status` checks in selection audits do not re-hash them.
