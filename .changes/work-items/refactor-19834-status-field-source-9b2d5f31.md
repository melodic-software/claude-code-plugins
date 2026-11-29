---
bump: minor
---

### Changed

- On Work status field storage the autonomous frontier and the morning brief read an item's hold from the field alone: a hold label, the human-gated role label included, holds nothing there. The tracker seam's "Reading an item's status" rule says so, and an unset value reads as `needs-triage`. Labels storage is unchanged.
