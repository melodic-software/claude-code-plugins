---
bump: patch
---

### Fixed

- `run-validity.py` names a denied Glob call's pattern beside its path (`` with-arm Glob `<path> <pattern>` ``), so the verdict line CI keeps says what the call was looking for, and the same-call-in-both-arms warning now compares the whole Glob call rather than its path alone.
