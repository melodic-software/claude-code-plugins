---
bump: patch
---

### Fixed

- The babysit-prs unattended merge gate lifts a canary demotion record once main's `scripts/silent-revert-acknowledged.txt` lists every culprit commit the record's pull request line names, in a row that reached main at or after the record was filed, so acknowledging a canary false positive lifts the demotion as the pr-verify fix instructions say, and the `babysit_lift.py close` lane closes it.
