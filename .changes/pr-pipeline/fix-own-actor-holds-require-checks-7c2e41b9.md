---
bump: patch
---

### Changed

- ci-status's merge-queue check for a queued pull request the lanes App did not open holds on the lanes App pin only with `merge.pin-hold: true`, and a trusted approval of the head lifts its pr-verify FAIL hold only with `merge.verify-approval-lift: true`; absent or false, it logs the pin that would have held and the approval that would have lifted.
- `merge.untrusted-removal-bot-hold`, off when absent or false: a label naming untrusted work, removed from a linked issue by a bot or by a listed person through an App, no longer holds a bot-authored pull request in the merge queue; true, another value or an unreadable config holds as before. A removal by a person off the trusted-actor list, or by an actor that does not read, still holds. A removal by a person off the trusted-actor list, or by an actor that does not read, still holds, and ci-status logs each bot or App removal that would have held.
- With `merge.diff-check.path-holds` false, the formatter-only proof needs no trusted approval for a trust-gate path, and a 3000-file list no longer reads the agent App list, commits or push history; true restores both.
