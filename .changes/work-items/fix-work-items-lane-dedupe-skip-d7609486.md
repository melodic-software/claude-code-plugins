---
bump: patch
---

### Fixed

- skip the interactive duplicate steps for a lane self-filing

  The track add Authorization gate already says the lane's contract dedupe
  stands in for the Duplicate check and that doubts go to the local note.
  The Duplicate-check and No-ticket steps now say they skip in that case
  instead of asking "Add anyway, merge, or skip?".
