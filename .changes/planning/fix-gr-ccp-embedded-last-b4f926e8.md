---
bump: patch
---

### Changed

- The awk programs of `check-open-questions.sh`, `check-plan-ready.sh`, `check-plan-outcome.sh` and `check-sweep.sh` are in their own files and share one set of fence functions. The checks exit 2 and name the file when one cannot be read.
