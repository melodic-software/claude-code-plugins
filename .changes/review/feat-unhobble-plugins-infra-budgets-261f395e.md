---
bump: patch
---

### Fixed

- `brief-reviewer` pins `effort: high` again, so callers that pass no effort, `/review:quality-gate` among them, do not run it at a lower session effort.
- `/review:fanout run-everything` never runs a tier-2 leaf below `medium` effort: a `verifier.fanout` effort of `low` is raised to `medium`.
