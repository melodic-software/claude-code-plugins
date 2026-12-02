---
bump: patch
---

### Fixed

- `/work-items:work --ci` marks a required check it could not run in the sandbox `"left_to_ci": true` in `not_done` when the PR's CI runs it (the check's output names it `CI only` or left to CI, or the issue names it as a PR or CI check), and does not stop for it, so the lane opens the PR and CI gates the check. A check that ran and failed, or one no CI job runs, still stops the run.
