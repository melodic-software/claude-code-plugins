---
bump: patch
---

### Fixed

- `behavior-probes` now ends a run that passed its timeout with SIGTERM and waits up to 10 seconds before SIGKILL, so the commands the run started end with it.
