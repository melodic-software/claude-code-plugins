---
bump: patch
---

### Fixed

- `/toolchain:check` prints the exit code of each declared prerequisite probe, so a probe that fails without output, such as `test -f`, no longer reads as present and lets the command run.
