---
bump: patch
---

### Changed

- Extract `natural`, `set_aside`, `newest_decision`, and `latest_decision` into `surface/interview_lookup.py` to remove the circular import between `exporters.py`, `interview_responses.py`, and `interview_state.py`.
