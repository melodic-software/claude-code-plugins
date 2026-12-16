---
bump: patch
---

### Fixed

- `/review:quality-gate security` dispatches the `security-reviewer` agent before it runs the native `security-review` command, so the command's own report no longer ends the run without the agent's review.
