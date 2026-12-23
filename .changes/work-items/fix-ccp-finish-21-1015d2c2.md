---
bump: patch
---

### Changed

- A generated tracker adapter now parses the arguments of every verb it scaffolds and shows them in its usage text, and its README shows the default host suffix correctly. The delivery report now measures merged commits that are signed, have an empty message or have no author date, refuses a date that does not exist, and runs through a symlinked path. `evaluate-schedule-precondition.sh` prints its usage when the item id is missing and refuses two rows with the same id, `backfill-capability-tier-labels.sh` names a missing `--repo` value, and the morning brief says why it could not read the lane identity.
