---
bump: patch
---

### Changed

- The architecture scan's three model legs are now calls to `maintenance-scan-architecture-find-leg.yml`, each passing only its own secret; their checks are named `Find / <leg> / Scan Leg`.
