---
bump: patch
---

### Fixed

- `/planning:interview` now looks for an earlier round's ledger only in the project's memory slice, never in Claude's auto-memory folder or elsewhere, so a run in a sandbox that confines reads to the project no longer trips permission denials.
