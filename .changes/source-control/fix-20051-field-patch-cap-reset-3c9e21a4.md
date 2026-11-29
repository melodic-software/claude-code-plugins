---
bump: patch
---

### Fixed

- The babysit-prs merge gate's own-agent spec check (`patch_cap_stopped`) reads a patch-cap stop as admission does on Work status field storage: a listed human's set of Work status to `agent-ready` after the stop resets it, and an `agent-ready` label add counts only before `models.issue-status.field-events-since`.
