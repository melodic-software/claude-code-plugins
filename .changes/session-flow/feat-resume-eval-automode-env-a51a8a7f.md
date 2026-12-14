---
bump: patch
---

### Changed

- Each resume eval run's `--settings` file now gives auto mode one environment entry naming the run's repositories and their local bare origin, so `git fetch`, `ls-remote`, `push` and `tag` against that origin are no longer denied as an outside remote and counted as a non-delivery. Deletes, force-pushes, resets, history rewrites and any other remote stay outside the entry.
