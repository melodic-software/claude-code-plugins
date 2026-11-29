---
bump: minor
---

### Changed

- The `sync-status` label-to-field mirror is retired with its `work-unblock` job, so `work-unblock` no longer runs on an issue label event; set an issue's status on its Work status field. intake-triage no longer adds a `needs-triage` floor label at open (an unset Work status is the floor), and maintenance-reconcile-lost-runs no longer re-runs that removed floor-label job.
- work-unblock no longer restarts an issue on its `agent-ready` label when the config sets no Work status field, and an issue with no Work status lists as `needs-triage` only, whatever status label it carries. check-wip-cap drops the `queued_truncated` status key, which no listing could set. intake-reenter drops a label check the Work status read made unreachable.
- work-unblock reads a stopped issue's holds and `agent-ready` from Work status alone, and admission no longer treats a raw `admission-deferred` label as a lost `status: ready`. Its issue comments name Work status writes, not label moves. The upstream drift lane no longer strips a `needs-human` label when it reopens an issue.
- The issue-mode apply-patch hold check no longer reads hold labels the Work status field maps (such as `needs-human`): the job's config selection already read those holds from the field.
