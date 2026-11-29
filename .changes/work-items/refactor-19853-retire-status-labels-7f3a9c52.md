---
bump: minor
---

### Changed

- On GitHub, `create-item` writes a `--labels` entry that names a `Work status` option (such as `agent-ready`, `needs-human` or `status: ready`) to the owner's `Work status` field instead of as a label, a hold state winning over the others, so filing works once those status labels are deleted. `/work-items:track add` applies no `needs-triage` floor label on field storage, where the unset field is the floor.
- On Work status field storage, `/work-items:triage` writes each outcome's status (`confirmed`, `ready`, `agent-ready`, `needs-human` and the side exits) to the Work status field and applies no status label, and dogfood filing applies no `needs-triage` floor label. The issue-body contract drops its `needs-triage` floor labels.
