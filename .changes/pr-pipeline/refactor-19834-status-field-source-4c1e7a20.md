---
bump: minor
---

### Changed

- Every lane reads an issue's status from the Work status field alone. A status label, a hold label included, no longer places or holds an issue: the readers drop every label `models.issue-status` maps and add only the field's state, and an issue with no trusted Work status lists as `needs-triage`, the floor. `sync-status` now writes a hold label a listed human adds to the field, post-triage writes the triage verdict's hold or escalation to the field, and intake re-entry starts on a comment or a Work status field change only. check-wip-cap and label-unblocked no longer list issues by the `agent-ready` or `admission-deferred` label.
