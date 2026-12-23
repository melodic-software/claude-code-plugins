---
bump: minor
---

### Added

- `noise-report.py --baseline` and `win-test.py` refuse to compare two results that ran on different models or judges, or that do not name them. They add a note when only the Claude Code version differs.

### Changed

- `run-validity.py` reports INVALID when a second model answered in the lead session, or when another model answered than the one the run asked for. Subagents may still use another model.
