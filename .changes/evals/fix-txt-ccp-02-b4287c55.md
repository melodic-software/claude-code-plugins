---
bump: patch
---

### Changed

- `/evals:plugin-eval` refuses a run without a sandbox backend only when a case requests `Bash` or `PowerShell`, as Claude Code does; `Write` and `Edit` cases run.
