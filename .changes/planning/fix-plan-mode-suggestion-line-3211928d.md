---
bump: patch
---

### Fixed

- `/planning:plan` opens the first reply of a run that will write a plan with the plan-mode suggestion and the `/plan` offer whenever native suggestions are on and the session is outside plan mode, instead of leaving it to a judgment of how complex the change is; an unattended run writes the Withheld line in its place.
