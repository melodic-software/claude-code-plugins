---
bump: patch
---

### Changed

- The awk and jq programs of `check-listing-budget.sh` and `check-evals-quality.sh` are in their own files. The checks exit 2 and name the file when one cannot be read.
