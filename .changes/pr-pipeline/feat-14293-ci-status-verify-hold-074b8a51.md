---
bump: minor
---

### Added

- pr-verify's resolver (`resolve-pr.mjs`) judges a ci-status run that failed on a step named `Require a pr-verify pass on this head` when that step wrote exactly one of its two lines for this pull request and head (`verifyMissingLine`, `verifyNotPassedLine`), alone or beside a hold an approval lifts or `do-not-merge`. No ci-status step of that name exists yet, so no run takes this path until one is added.
- `pr-dispatch-feedback.yml`'s `rerun-ci-status` job runs after a PR Verify run that uploaded a verdict, naming that verdict's pull request and head (new `post-verify-notes` outputs `verdict-pr` and `verdict-head`). It re-runs ci-status only when the run's `Require a pr-verify pass on this head` step and the head's `pr-verify` status disagree (the step failed and the status is success, or the step passed and the status is anything else); a run with no such step, or with it skipped, is left alone. It reads the head's combined status once (fail closed on a list cut short).
- `maintenance-reconcile-lost-runs` counts a verify-hold line as a companion of a review stop, a pending review and a rate-limit floor note.

### Changed

- `rerun-ci-status` waits for `post-verify-notes` and `lift-verify-fail`, so a trusted approval's re-run starts after the lift has posted its `pr-verify` success rather than beside it.
