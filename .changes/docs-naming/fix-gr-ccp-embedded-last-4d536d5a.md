---
bump: patch
---

### Changed

- The awk and jq programs of `inventory.sh`, `apply-rename.sh` and `setup-check.sh` are in their own files. `inventory.sh` and `setup-check.sh` exit 2 and name the file when one cannot be read.
