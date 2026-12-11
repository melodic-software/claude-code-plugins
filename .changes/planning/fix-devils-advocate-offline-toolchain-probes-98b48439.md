---
bump: patch
---

### Fixed

- `/planning:devils-advocate` keeps a local toolchain run that checks a claim offline: it installs nothing and turns off the tool's telemetry and background update checks first, so a sandboxed run is not denied network access.
