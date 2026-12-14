---
bump: patch
---

### Fixed

- **`code-review` and `security-review` no longer name the retired `claude-review` and `claude-security-review` reusable workflows as their callers.** The skill bodies and their bundled-skill verification records describe a CI workflow that invokes the skill, and `security-review` names seat-run mode as its other route.
