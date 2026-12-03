---
bump: patch
---

### Fixed

- A `mkdir` lock no longer admits two holders under uutils `mkdir` 0.10 (Ubuntu 26.04), which exits 0 after losing a race: the lock is held only once a file created under `noclobber` succeeds.
