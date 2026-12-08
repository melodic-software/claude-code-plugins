---
bump: patch
---

### Fixed

- The babysit safety reference now says `/source-control:pull-request` may arm auto-merge, pinned to the head, once both AI review lanes passed on that head, no review thread is unresolved and a merge-risk rating exists where one is required, as its merge phase already does; it no longer names merge scripts and branch writers that no longer exist.
