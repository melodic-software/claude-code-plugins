---
bump: patch
---

### Changed

- The larger awk programs inside the detector, the quote check and the rule-glob check are now files of their own beside each script. The git hooks install the two that they need. Output and exit codes are unchanged, except that the detector, the index and the glob check stop with exit code 2 when an incomplete copy lacks `rule-paths.awk`.
