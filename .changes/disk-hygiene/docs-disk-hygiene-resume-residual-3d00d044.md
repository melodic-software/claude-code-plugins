---
bump: patch
---

### Changed

- The clean safety model now records as an accepted residual that the resume notice covers Bash and PowerShell removals only inside scanned directories, narrower than the guard while a run is open (which denies all Bash but the engine and read-only commands, and gates PowerShell deletion, at any path), because the notice is advisory, not a gate.
