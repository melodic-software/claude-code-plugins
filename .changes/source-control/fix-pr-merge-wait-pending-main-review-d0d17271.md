---
bump: patch
---

### Fixed

- babysit-prs: a lane-source pull request whose main-run review for the current head is still pending (the head's PR Require Checks run or a pr-review-main run titled for it has not completed) is unbound as `main-review-pending` with no carried CRITICAL count, so the merge gate waits for that review instead of escalating to a person on an earlier head's count.
