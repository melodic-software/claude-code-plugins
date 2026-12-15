---
bump: patch
---

### Fixed

- `/review:code-review` and the lane hunter now count a bulk call's added cost as a failure on the pull request's head when it can pass the job's time budget or the service's timeout at the call's stated limit.
