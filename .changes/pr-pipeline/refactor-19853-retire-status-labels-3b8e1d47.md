---
bump: minor
---

### Changed

- The `sync-status` label-to-field mirror is retired with its `work-unblock` job, so `work-unblock` no longer runs on an issue label event; set an issue's status on its Work status field. intake-triage no longer adds a `needs-triage` floor label at open (an unset Work status is the floor), and maintenance-reconcile-lost-runs no longer re-runs that removed floor-label job.
