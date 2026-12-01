---
bump: patch
---

### Fixed

- `network-listeners` now runs in the elevated pass. A standard token cannot open system processes (`wininit`, `services`) or a service's child processes (such as `tailscaled`'s), so their listeners stayed unresolved and the check read `UNKNOWN` even after an elevated pass. The admin token resolves their image paths, and the imported result replaces the standard one.
