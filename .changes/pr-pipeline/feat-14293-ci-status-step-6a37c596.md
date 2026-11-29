---
bump: minor
---

### Added

- `ci-status`'s `Require a pr-verify pass on this head` step, after the review-lanes step on a non-draft `pull_request` head from this repository into the default branch: for an author pr-verify judges it reads the head's combined status once and fails until its `pr-verify` state is success, with one error line, `merge-holds.mjs`'s `verifyMissingLine` when the head has no state and `verifyNotPassedLine` otherwise, taken from the hold config's copy, the one pr-verify's resolver reads the line with. A hold config whose `merge-holds.mjs` has no such line holds no head. A read that fails, a status list cut short, or a hold config with no `merge-holds.mjs` fails with a re-run line pr-verify does not judge. An author pr-verify does not judge, and the lanes App's change to `merge.baseline-file` alone, pass with no read.
- The `Report an author pr-verify does not judge as the pr-verify status on the head` step has id `verify_author` and writes `judged=true` or `judged=false` to its outputs; an error exit writes none.
- The ci-status read helper's `baseline_only <user.json> <files.jsonl> <baseline-file>`, the base config's `merge-holds.mjs` `baselineOnly` over a file list, used by the queue-hold step and the new step, and `verify_hold_line <number> <head> <state>`, the base config's hold line, used by the new step.
- `pr-verify.yml`'s `report-status`, after re-posting an already-judged head's verdict (a path that uploads no verdict), uploads a `verify-status-<pr>-<head>` marker (1 day). `pr-dispatch-feedback.yml`'s `post-verify-notes` reads its name from the run's artifact listing into `verdict-pr` and `verdict-head`, so `rerun-ci-status` re-runs that head's ci-status as it does after a verdict.

### Changed

- A `pull_request` `CI Status` now stays red on a head pr-verify judges until its `pr-verify` status is success, so GitHub refuses an enqueue before pr-verify's pass; the verdict's `rerun-ci-status` re-runs ci-status once the status lands.
- `VERIFY_HOLD_STEP`, `VERIFY_STATES`, `verifyMissingLine` and `verifyNotPassedLine` move from `resolve-pr.mjs` to `merge-holds.mjs`, which the resolver imports them from.
