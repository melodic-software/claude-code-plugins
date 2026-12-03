# Lanes overview and execution: gates

Every lane id in `lane-rules.json` has a `lanes:` section (`lane-ids.test.mjs` fails on one
without), since check-kill-switch's lane gate stops a lane whose section it cannot read. A gate
that passes `lane` ([check-kill-switch](../../../../.github/actions/check-kill-switch/README.md)) reads
the section through `configFromBase` after both kill switches proceed, so a section can stop a lane
but never turn on one a kill-switch variable, or a per-lane variable such as
`CLAUDE_REVIEW_DISABLED`, `CLAUDE_SECURITY_REVIEW_DISABLED` or `CLAUDE_EVALS_DISABLED`, turned off;
those stay repository variables. It stops the lane before its model as `lane-off` when `enabled:
false` or the section cannot be read, `at-cap` when the open issues carrying `open-label` reach
`max-open` (unset: no cap; 0 stops before any read), and `not-due` when the gate names a
`done-job` and fewer than `every-days` (default 1) calendar days passed since the newest completed
main run whose `done-job` job succeeded (read back through the newest 400 runs). `enabled: false`
also turns every slot of the lane off. The read runner's `check-broker` gate passes its caller's
lane (`pr-refine`, `pr-unblock`, its four model lanes `pr-unblock-resolve-conflicts`,
`pr-unblock-address-feedback`, `pr-unblock-review-dependency` and `pr-unblock-fix-ci`,
`intake-triage`, `work-resolve-issue`), and the
`pr-review-hosted` and `pr-review-security-hosted` gates pass theirs beside their variables, as do
the first gates of `pr-review-main`, `pr-verify`, `pr-rate-merge-risk`,
`maintenance-measure-skill-edit`, `pr-merge`, `work-unblock`, `upstream-apply-changelog`,
`maintenance-tidy-code-upkeep`, `maintenance-audit-lane-runs` and `post-merge-test-mutation`.
`pr-run-plugin-evals` reads its section beside `CLAUDE_EVALS_DISABLED` at its trigger and compare
gates and, through the eval leg's `lane-block` input, before each eval leg's model.
`pr-require-checks` runs no model and keeps no gate; `lane-gate.test.mjs` records why.
`pr-unblock` activity lanes and `post-merge-test-mutation` do not pause globally on `needs-human`
items (`wip.held-cap` is alert-only, so parked escalations emit warnings without freezing unrelated
PR unblock or mutation runs). A lane block may still set `max-open` explicitly (`open-kind` defaults
to `issues`; `open-kind: all` counts pull requests as well as issues).
