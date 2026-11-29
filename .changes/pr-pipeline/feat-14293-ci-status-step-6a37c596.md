---
bump: minor
---

### Added

- `ci-status`'s `Require a pr-verify pass on this head` step, after the review-lanes step on a non-draft `pull_request` head from this repository into the default branch: for an author pr-verify judges it reads the head's combined status once and fails until the pull request's `pr-verify` state is success, with one error line, `merge-holds.mjs`'s `verifyMissingLine` when the pull request has no state and `verifyNotPassedLine` otherwise, taken from the hold config's copy (`verifyHold`), the one pr-verify's resolver reads the line with. A hold config whose `merge-holds.mjs` has no `verifyHold` holds no head. A read that fails, a status list cut short, or a hold config with no `merge-holds.mjs` fails with a re-run line pr-verify does not judge. An author pr-verify does not judge, and the lanes App's change to `merge.baseline-file` alone, pass with no read.
- `merge-holds.mjs` `verifyState`, a pull request's `pr-verify` state in a head's combined status: the latest `pr-verify` status counts only when its description starts `#<pr>:` and a space, so another pull request's status at the same commit, or a success no verdict wrote, is none. `verifyHold` builds the step's line from it, and `node merge-holds.mjs verify-state <pr>` reads it from stdin for `rerun-ci-status`, `report-status` and `lift-verify-fail`, so all four judge the state by one rule.
- The `Report an author pr-verify does not judge as the pr-verify status on the head` step has id `verify_author` and writes `judged=true` or `judged=false` to its outputs once it has decided the author; an exit before that writes none.
- The ci-status read helper's `baseline_only <user.json> <files.jsonl> <baseline-file>`, the base config's `merge-holds.mjs` `baselineOnly` over a file list, used by the queue-hold step and the new step, and `verify_hold <number> <head>`, the base config's `verifyHold` over the combined status on stdin, used by the new step.
- `pr-verify.yml`'s `report-status`, after re-posting an already-judged head's verdict (a path that uploads no verdict), uploads a `verify-status-<pr>-<head>` marker (1 day), named by `write-verdict.mjs` `verifyStatusMarker`. `pr-dispatch-feedback.yml`'s `post-verify-notes` reads its name from the run's artifact listing into `verdict-pr` and `verdict-head`, so `rerun-ci-status` re-runs that head's ci-status as it does after a verdict.

### Changed

- A `pull_request` `CI Status` now stays red on a head pr-verify judges until its `pr-verify` status is success for that pull request, so GitHub refuses an enqueue before pr-verify's pass; the verdict's `rerun-ci-status` re-runs ci-status once the status lands.
- `report-status` and `lift-verify-fail` start each `pr-verify` description with `#<pr>:` and a space, binding the status to the pull request it judged. `report-status` re-posts an already-judged verdict while the head has no status for that pull request, so a status another pull request at the same commit earned gives way; an already-judged result with no pull request number now fails the job instead of posting.
- `pr-rate-merge-risk.yml` takes pr-verify's trigger: a `pr-require-checks` run that failed only on ci-status's holds, which `resolve-pr.mjs` reads as pr-verify does, so the rating runs beside pr-verify instead of after its pass and ci-status's re-run.
- `VERIFY_HOLD_STEP`, `VERIFY_STATES`, `verifyMissingLine` and `verifyNotPassedLine` move from `resolve-pr.mjs` to `merge-holds.mjs`, which the resolver imports them from.
