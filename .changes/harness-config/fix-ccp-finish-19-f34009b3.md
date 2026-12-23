---
bump: patch
---

### Changed

- The settings, permission-state, instruction and automation-gap audits report several edge cases correctly: empty hook matchers, drop-in managed settings, nested code fences, files that are not UTF-8 and files in a merge conflict. An option given without its value is now an error, a hooks file without its `hooks` key is named as not loaded, `--scopes --block` runs both stages, and a heartbeat no longer reopens a released lease.
- On Windows, the permission-state report follows the documented order of managed sources: an HKLM policy replaces the managed settings files unless it sets `managedSourcesBehavior` to `merge`, and an HKCU policy counts only when no managed settings file sets a policy.
