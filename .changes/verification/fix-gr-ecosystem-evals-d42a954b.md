---
bump: patch
---

### Fixed

- `/verification:confirm` names `/verification:measure` in its reply when it redirects an improvement claim there, and says that the baseline is captured at planning time.
- Its direct mechanical checks print the exit code of each declared prerequisite probe and judge by it, so a probe that fails without output, such as `test -f`, no longer reads as present.
