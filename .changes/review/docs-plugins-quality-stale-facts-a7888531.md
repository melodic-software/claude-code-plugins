---
bump: patch
---

### Fixed

- The `code-review` and `security-review` skill bodies no longer name the retired `claude-review` and `claude-security-review` reusable workflows as their callers; they describe a CI workflow that invokes the skill, and `security-review` names seat-run mode as its other route. The skill descriptions keep their trigger phrases.
- The README opening counts ten agents, matching the agents table.
