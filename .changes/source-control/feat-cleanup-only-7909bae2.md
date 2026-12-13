---
bump: minor
---

### Added

- On Linux and WSL, `python3 -I -B scripts/worktree-inventory.py --report-only`
  records the configured worktree backlog in one private local report. Missing
  roots and incomplete listings return a failure. The inventory never invokes
  cleanup or review.
