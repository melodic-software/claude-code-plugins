---
bump: patch
---

### Fixed

- `/machine-health:setup check` no longer FAILs a custom check registered for another OS when its script is absent on this host; such entries report as INFO, since the audit runs only this OS's checks and an overlay synced to hosts of several OSes may carry only this OS's scripts.
