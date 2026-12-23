---
bump: patch
---

### Fixed

- `/testing:write` writes the failing test and watches it fail before the fix, also when the request says to skip it.
- `/testing:write` runs its checklist after every cycle again, not once before reporting done.
