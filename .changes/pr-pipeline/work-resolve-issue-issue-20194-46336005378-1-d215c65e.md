---
bump: minor
---

### Changed

- The compare verdict's loss floor is now the post-merge revert's: two runs' worth of a score, 2 divided by the run count, set by the arm with fewer runs when the counts differ (`lossFloor` in `compare-verdict.mjs`). It gates a case's mean-score drop and each grader's pass-rate drop, replacing the fixed 0.15 mean drop and the two-fewer-passing-runs grader drop, so at `runs: 3` a one-run drop (1/3 to 0/3) passes and a two-run drop is a LOSS. The count of graders that cannot show a loss now holds every grader whose before pass rate is under the floor (1/3 at `runs: 3`), not only those at 0. `docs/review/evals.md` states the floor once under "Reading a result" and no longer calls it reported, not gating.
