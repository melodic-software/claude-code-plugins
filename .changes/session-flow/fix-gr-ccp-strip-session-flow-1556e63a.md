---
bump: patch
---

### Changed

- `--help` of `parse_transcript.py`, `lane_legs.py`, `lane_leg_messages.py`, `observer_extract.py` and `observer_labels.py` prints the whole description of the inputs, outputs and exit codes, and the skills point to it.
- Scripts and tests hold fewer comments and lint suppressions. `/session-flow:audit-sessions` reads each stored transcript once more after the update, because the code of its collector changed.
