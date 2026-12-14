---
bump: patch
---


### Fixed

- `/evals:plugin-eval` says, where Run step 3 creates the run root, that the `r-` prefix costs two of the 24 characters the run directory may hold, so a 12-character `$HOME` needs five `X`s.
