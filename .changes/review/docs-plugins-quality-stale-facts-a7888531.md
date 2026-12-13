---
bump: patch
---

### Fixed

- `code-review` and `security-review` no longer name the retired `claude-review` and `claude-security-review` reusable workflows as their callers, or point at the deleted ci-workflows `pr-review-cli.yml` for hold classes; they describe a CI workflow that invokes the skill, and `security-review` names seat-run mode as its other route.
- The README opening counts ten agents, matching the agents table.
