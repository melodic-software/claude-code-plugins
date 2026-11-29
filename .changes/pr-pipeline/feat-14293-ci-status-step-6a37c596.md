---
bump: minor
---

### Added

- `ci-status`'s `Require a pr-verify pass on this head` step, after the review-lanes step on a non-draft `pull_request` head from this repository into the default branch: for an author pr-verify judges it reads the head's combined status once and fails until its `pr-verify` state is success, with one error line, `resolve-pr.mjs`'s `verifyMissingLine` when the head has no state and `verifyNotPassedLine` otherwise. A read that fails or a status list cut short fails with a re-run line pr-verify does not judge. An author pr-verify does not judge, and the lanes App's change to `merge.baseline-file` alone, pass with no read.
- The `Report an author pr-verify does not judge as the pr-verify status on the head` step has id `verify_author` and writes `judged=true` or `judged=false` to its outputs; an error exit writes none.
- The ci-status read helper's `baseline_only <user.json> <files.jsonl> <baseline-file>`, the base config's `merge-holds.mjs` `baselineOnly` over a file list, used by the queue-hold step and the new step.

### Changed

- A `pull_request` `CI Status` now stays red on a head pr-verify judges until its `pr-verify` status is success, so GitHub refuses an enqueue before pr-verify's pass; the verdict's `rerun-ci-status` re-runs ci-status once the status lands.
