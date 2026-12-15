---
bump: none
---

Internal only: `test_run_validity.py` covers the same-plugin dispatch exemption in `run-validity.py`'s skill-fired check, including a dispatch grader bound to other args and one with a missing or invalid input match, the final verdict of unread and fired dispatch rows, and the measured rate under `--measured-fire`. Behavior is unchanged.
