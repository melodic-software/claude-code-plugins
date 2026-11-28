---
bump: minor
---

### Changed

- The monitoring lane's signal 6 reads the newest scheduled run of every workflow under `.github/workflows/` with an `on.schedule` trigger, not a hand-kept list of two, so a new scheduled lane such as `maintenance-scan-architecture` is watched as soon as its file lands. `pr-require-checks` stays with signal 1 (main red). A run that ended `failure` or `timed_out` fires, and the finding lists the failed jobs' failure annotations, read from the run, in place of per-workflow prose about what a failure means. The incident title is now "Fix the failing scheduled workflow".
