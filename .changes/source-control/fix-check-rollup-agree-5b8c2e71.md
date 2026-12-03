---
bump: patch
---

### Fixed

- `/source-control:pull-request monitor` (`monitor-poll.sh`) now reports a check run that ends `stale` or `startup_failure` as `fail` instead of leaving it pending forever, and reads a completed run with no conclusion as pending instead of failing the whole checks read.
- `/source-control:babysit-prs`: the REST check rollup reads every commit status, not only the first 30, and keeps a workflow's `push` and `pull_request` runs apart, so a later success on one event no longer hides a failure on the other.
