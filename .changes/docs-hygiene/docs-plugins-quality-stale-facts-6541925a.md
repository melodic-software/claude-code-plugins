---
bump: patch
---

### Fixed

- `compress` applies the exit-status lint rule (a clean baseline followed by a non-zero exit) only when the lint command takes just the edited file, so a whole-repo run no longer reverts a good edit for another file's failure.
- `compress` and `extract-ssot` reference files point at the sections that now hold the restatement rule and the code and config output-type rows.
