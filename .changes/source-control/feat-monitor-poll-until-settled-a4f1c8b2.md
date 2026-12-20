---
bump: minor
---

### Added

- Added `--until-settled` to `pull-request/scripts/monitor-poll.sh` (and allowed it in `monitor-poll-background-gate.sh`) so background watches wait until all pending checks settle in one wakeup while failing fast on check failures, cancellations, new review comments, unresolved thread changes, `PR-VERIFY` verdicts, or outages.
- Added `--contract` to `pull-request/scripts/check-body-sections.sh` to validate both the default required PR body sections (`Summary`, `Fix`, `Verification`, `Related`) and issue linkage before `gh pr create`.
