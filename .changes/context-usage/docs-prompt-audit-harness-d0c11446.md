---
bump: patch
---

### Fixed

- The setup check and reader contract now match the module: `staleness_seconds` alone in zones.json loads silently, an unreadable zones.json shows a `head:` error, old key names carry no end date, and the cloud note says only the module (not the plugin's hooks) is untested there.
