---
bump: patch
---

### Fixed

- `/review:code-review` and the lane hunter and verifier now count a bulk call's added cost as a failure on the pull request's head when it can exceed the job's time budget or the service's timeout at the limit the code sets.
