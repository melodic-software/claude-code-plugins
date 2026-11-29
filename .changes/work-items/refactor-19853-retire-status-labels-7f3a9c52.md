---
bump: minor
---

### Changed

- On GitHub, `create-item` writes a `--labels` entry that names a `Work status` option (such as `agent-ready`, `needs-human` or `status: ready`) to the owner's `Work status` field instead of as a label, a hold state winning over the others, so filing works once those status labels are deleted. `/work-items:track add` applies no `needs-triage` floor label on field storage, where the unset field is the floor.
- On Work status field storage, `/work-items:triage` writes each outcome's status (`confirmed`, `ready`, `agent-ready`, `needs-human` and the side exits) to the Work status field and applies no status label, and dogfood filing applies no `needs-triage` floor label. The issue-body contract drops its `needs-triage` floor labels.
- On GitHub, `create-item` stops with exit 8 and creates nothing when it cannot read the owner's Work status field (a 404, an owner with no issue fields, still files with labels), so a failed read never files a status as a label. On Work status field storage, `/work-items:morning-brief` searches the stuck labels on pull requests only.
- On Work status field storage, `/work-items:morning-brief` reads the queue counts and parked decisions from the field without first requiring the status labels to exist or listing issues by the decision label.
