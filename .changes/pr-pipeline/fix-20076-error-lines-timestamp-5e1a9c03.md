---
bump: patch
---

### Fixed

- pr-verify counts only the runner's timestamped error lines when it reads a failed CI Status log. Each step's env block echoes the pull request body without timestamps on its continuation lines, so a body line starting with the runner's error marker counted as an error, the held-run check failed, and the head was skipped as `not-a-passing-run` and never judged.
