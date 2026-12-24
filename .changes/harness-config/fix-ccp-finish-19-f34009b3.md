---
bump: patch
---

### Changed

- The settings, instruction and automation-gap audits report several edge cases correctly: empty hook matchers, drop-in managed settings, nested code fences, files that are not UTF-8 and files in a merge conflict. An option given without its value is now an error, a hooks file without its `hooks` key is named as not loaded, and a heartbeat no longer reopens a released lease.
