---
bump: patch
---

### Changed

- merge-holds.mjs `HOLD_SWITCHES` and `holdSwitches` decide every `merge.*` hold switch (`untrusted-removal-bot-hold`, `pin-hold`, `verify-approval-lift`, `diff-check.path-holds`, `diff-check.high-path-floor`): only true is on and only false is off (all lowercase, capitalized or all uppercase, quoted or not), and absent, unreadable or any other value takes the switch's default (true for `untrusted-removal-bot-hold`, false for the rest). ci-status and the merge-queue check take the decided values from its `switches` command instead of their own yq reads; enable-auto-merge and the work-resolve-issue outcome read them through it. A `path-holds` value that is neither true nor false, which the schema rejects, no longer turns the outcome's path holds on. `hold-switches.test.mjs` holds the babysit gate's and the merge guard's copies of the rule to it.
