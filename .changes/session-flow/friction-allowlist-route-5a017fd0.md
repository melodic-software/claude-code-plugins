---
bump: minor
---

### Changed

- `/session-flow:audit-friction` step 7 now hands allowlist fixes for read-only command prompts to the bundled `fewer-permission-prompts` skill when it resolves, instead of drafting those allow rules into the user-run script; every other blocked settings edit stays in the script. A `## Boundary` section and `reference/native-surfaces.md` hold the decision and its live pointers.
