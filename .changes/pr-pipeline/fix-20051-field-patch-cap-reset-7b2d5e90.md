---
bump: patch
---

### Fixed

- Admission's patch-cap stop (`patchCapStopped`) resets when a listed human sets Work status to `agent-ready` after it, read from the field's events, as their `agent-ready` label add did before the field held issue status. `statusReader` gains `field()`, the Work status field id.
