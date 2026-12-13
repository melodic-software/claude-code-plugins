---
bump: patch
---

### Fixed

- `/implementation:implement-dispatch` offers `/batch`, or writes the withheld line under `--unattended`, for a large change split into independent units even when each unit needs its own rewrite, and asks no question in that unattended reply.
