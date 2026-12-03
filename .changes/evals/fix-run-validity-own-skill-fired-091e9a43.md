---
bump: patch
---

### Fixed

- `run-validity.py` no longer treats a required Skill call aimed only at another plugin's skill as the check that the suite's own skill fired, so a failing behavior grader stays a scored FAIL instead of making the run INVALID.
