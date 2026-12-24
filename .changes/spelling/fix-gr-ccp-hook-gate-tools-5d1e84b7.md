---
bump: patch
---

### Changed

- The `pre-commit` spelling check no longer starts several processes for each staged file to look for a generated-file marker, so a commit of many files is faster, most of all on Windows. A partly staged file is still judged by its staged copy.
