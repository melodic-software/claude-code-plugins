---
bump: minor
---

### Added

- check-kill-switch takes a `lane` input: after both kill switches proceed it reads the lane's `lanes.<id>` block through resolve-config and stops the lane before its model as `lane-off` (`enabled: false`, or a block it cannot read), `at-cap` (the open issues carrying the new `open-label` reach the new `max-open`; unset is no cap) or `not-due` (inside `every-days` of the last main run whose `done-job` succeeded). A block can stop a lane but never start one a kill-switch or per-lane variable turned off; `CLAUDE_REVIEW_DISABLED`, `CLAUDE_SECURITY_REVIEW_DISABLED` and `CLAUDE_EVALS_DISABLED` stay repository variables. The read runner's first gate (`pr-refine`, `pr-unblock`, `intake-triage`, `work-resolve-issue`), the `pr-review-hosted` and `pr-review-security-hosted` gates, the first gates of `pr-review-main`, `pr-verify`, `pr-rate-merge-risk`, `maintenance-measure-skill-edit`, `pr-merge`, `work-unblock`, `upstream-apply-changelog`, `maintenance-tidy-code-upkeep`, `maintenance-audit-lane-runs`, `post-merge-test-mutation` and `pr-run-plugin-evals` (beside `CLAUDE_EVALS_DISABLED`, through the eval leg's new `lane-block` input), and `maintenance-scan-architecture`'s gate pass it. `pr-require-checks` runs no model and keeps no gate.
- `pr-unblock` and `post-merge-test-mutation`, the two model lanes a merge starts with no WIP cap, cap at `max-open: 10` open `needs-human` items, the value of `wip.held-cap`. Their new `open-kind: all` counts pull requests as well as issues, since pr-unblock labels the pull request it escalates; `open-kind` defaults to `issues`.
- Every lane id in `lane-rules.json` has a `lanes:` section, and `lane-ids.test.mjs` fails on one without.

### Changed

- `maintenance-scan-architecture` takes its `lane-off`, `at-cap` and `not-due` stops from the shared gate; its own step keeps `reads-unconfined` and `no-merges`. Its open-items cap moves from `find_open_item_cap` (default 5) to `lanes.maintenance-scan-architecture.max-open: 5`, which `File Findings` also files under.
