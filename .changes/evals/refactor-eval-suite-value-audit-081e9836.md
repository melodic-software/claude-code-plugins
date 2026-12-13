---
bump: minor
---

### Added

- **Counter mode for `audit-suite.py`.** `--counter` prints one count summed over several plugin directories, in the shape a counter ceiling reads: `uncalibrated_judged`, `legacy_sets`, or, with `--size-guide N`, one `cases_over_guide` line per skill past N. The JSON report gains `cases_per_skill` and a `legacy_sets` count.

### Changed

- **Fewer, sharper eval cases.** Removes 6 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).
