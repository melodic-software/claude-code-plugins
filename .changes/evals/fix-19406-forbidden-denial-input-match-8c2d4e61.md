---
bump: patch
---

### Fixed

- `run-validity.py` sets aside a denied call that a failed `max: 0` `tool_used` grader forbids when that grader's `input_match` matches the call's compact JSON input, not only when the grader has no `input_match`, so a denied write to the run's config `CLAUDE.md`, which such a grader already scores as the run's failure, no longer makes the run INVALID.
