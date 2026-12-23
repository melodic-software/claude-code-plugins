---
bump: patch
---

### Changed

- `/coupling:reduce` scripts classify and compare fewer files for the same output: `cross-repo-dups.py` no longer reads variants past its cap, and `value-sites.py find` classifies only files with a match.
