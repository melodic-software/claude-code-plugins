---
bump: minor
---

### Added

- check-kill-switch takes a `lane` input: after both kill switches proceed it reads the lane's `lanes.<id>` block through resolve-config and stops the lane before its model as `lane-off` (`enabled: false`, or a block it cannot read), `at-cap` (the open issues carrying the new `open-label` reach the new `max-open`; unset is no cap) or `not-due` (inside `every-days` of the last main run whose `done-job` succeeded). A block can stop a lane but never start one a kill-switch or per-lane variable turned off; `CLAUDE_REVIEW_DISABLED`, `CLAUDE_SECURITY_REVIEW_DISABLED` and `CLAUDE_EVALS_DISABLED` stay repository variables. The read runner's first gate (`pr-refine`, `pr-unblock`, `intake-triage`, `work-resolve-issue`), the `pr-review-hosted` and `pr-review-security-hosted` gates, the first gates of `pr-review-main`, `pr-verify`, `pr-rate-merge-risk` and `maintenance-measure-skill-edit`, and `maintenance-scan-architecture`'s gate pass it.
- Every lane id in `lane-rules.json` has a `lanes:` section, and `lane-ids.test.mjs` fails on one without.

### Changed

- `maintenance-scan-architecture` takes its `lane-off`, `at-cap` and `not-due` stops from the shared gate; its own step keeps `reads-unconfined` and `no-merges`. Its open-items cap moves from `find_open_item_cap` (default 5) to `lanes.maintenance-scan-architecture.max-open: 5`, which `File Findings` also files under.
