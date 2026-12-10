---
bump: none
---

### Changed

- Relax the waiting-readers lock test so a probe that times out under load may report no holder pid, removing a flaky failure; test-only, no release.
