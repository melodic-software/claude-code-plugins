---
bump: patch
---

### Changed

- Each resume eval run's `--settings` file now gives auto mode one environment entry naming the run's repositories and their local bare origin. The entry adds no allow rule: it gives the classifier the context to allow `git fetch`, `ls-remote`, `push` and `tag` against that origin instead of denying them as an outside remote, which the eval counts as a non-delivery. Deletes, force-pushes, resets, history rewrites and any other remote stay outside the entry.
