---
bump: patch
---

### Changed

- The jq and awk programs of `emit-findings.sh`, `check-stamps.sh` and `extract-breadcrumbs.sh` are in their own files. The scripts exit 2 and name the file when one cannot be read.
