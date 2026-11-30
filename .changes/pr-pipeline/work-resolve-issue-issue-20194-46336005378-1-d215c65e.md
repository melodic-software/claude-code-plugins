---
bump: minor
---

### Changed

- The compare verdict's loss floor is now the post-merge revert's: two runs' worth of a score, 2 divided by the run count, set by the arm with fewer runs when the counts differ (`lossFloor` in `compare-verdict.mjs`). It gates a case's mean-score drop and each grader's pass-rate drop, replacing the fixed 0.15 mean drop and the two-fewer-passing-runs grader drop, so at `runs: 3` a one-run drop (1/3 to 0/3) passes and a two-run drop is a LOSS. The count of graders that cannot show a loss now holds every grader whose before pass rate is under the floor (1/3 at `runs: 3`), not only those at 0. `docs/review/evals.md` states the floor once under "Reading a result" and no longer calls it reported, not gating.
- A compare whose smaller arm ran a case fewer than 3 times is now VOID, not PASS: at 1 run the floor allows no loss and at 2 runs only a full collapse, so such a run cannot release the eval merge hold.
- The compare run's pull request comment now follows the lane output format: the `<!-- pr-run-plugin-evals:compare -->` writer marker, a `pr-run-plugin-evals / compare` heading, a verb-first verdict line (`Passed:`, `Failed:` or `Voided:` with the reasons), at most five bullets, and the case table, loss rule and VOID graders in one collapsed `<details>` block. The eval-pair record lines are unchanged and still posted only on a PASS.
