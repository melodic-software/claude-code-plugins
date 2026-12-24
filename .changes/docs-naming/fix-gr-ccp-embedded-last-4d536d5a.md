---
bump: patch
---

### Changed

- The awk and jq programs of `inventory.sh`, `apply-rename.sh` and `setup-check.sh` are in their own files. They exit 2 and name the file when one cannot be read.
