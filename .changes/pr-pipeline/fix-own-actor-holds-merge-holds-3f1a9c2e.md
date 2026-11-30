---
bump: patch
---

### Changed

- `merge.pin-hold` and `merge.verify-approval-lift`, both off by default: ci-status and the merge queue's early check hold no pull request on the lanes App pin, and a trusted approval of the head lifts no pr-verify hold or FAIL, until the switch is true. ci-status logs each hold or lift a switch turned off.
- `merge.diff-check.path-holds` absent, unreadable or any value but true is off everywhere merge-holds.mjs reads it, an unreadable hold-path or file list included. enable-auto-merge still refuses to arm a pull request whose file list did not read, since the cost hold reads that list.
