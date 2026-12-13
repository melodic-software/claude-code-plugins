---
bump: patch
---

### Fixed

- `/implementation:implement-dispatch` offers `/batch` (or writes the withheld line under `--unattended`) for a large change split into independent units even when each unit needs its own rewrite, keeps an unattended reply free of questions, and with `native_suggestions` off leaves `/batch` out of the reply entirely.
