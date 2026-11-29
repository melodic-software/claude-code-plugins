---
bump: minor
---

### Changed

- On GitHub, `create-item` writes a `--labels` entry that names a `Work status` option (such as `agent-ready`, `needs-human` or `status: ready`) to the owner's `Work status` field instead of as a label, a hold state winning over the others, so filing works once those status labels are deleted. `/work-items:track add` applies no `needs-triage` floor label on field storage, where the unset field is the floor.
- On Work status field storage, `/work-items:triage` writes each outcome's status (`ready`, `agent-ready`, `needs-human` and the side exits) to the Work status field and applies no status label; a passed verification writes no `confirmed` value, so an outcome that stops leaves the item raw; and dogfood filing applies no `needs-triage` floor label.
- On GitHub, `create-item` reads the owner's Work status field only when a `--labels` entry is a status name, and stops, creating nothing, when that read fails (exit 4 on a 401 or 403; a 404, an owner with no issue fields, still files with labels), so a failed read never files a status as a label. On Work status field storage, `/work-items:morning-brief` searches the stuck labels on pull requests only.
- On Work status field storage, `/work-items:morning-brief` reads the queue counts and parked decisions from the field without first requiring the status labels to exist or listing issues by the decision label.
