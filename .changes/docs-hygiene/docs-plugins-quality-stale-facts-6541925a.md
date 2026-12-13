---
bump: patch
---

### Fixed

- `compress` applies the exit-status lint rule (a clean baseline followed by a non-zero exit) only when the lint command takes just the edited file, so a whole-repo run's change in exit status alone no longer reverts a good edit; a rising failure count in another file still reverts it.
- `compress` and `extract-ssot` reference files point at the sections that now hold the restatement rule and the code and config output-type rows.
