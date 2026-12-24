---
bump: patch
---

### Changed

- On Windows, the permission-state report follows the documented order of managed sources: an HKLM policy replaces the managed settings files unless it sets `managedSourcesBehavior` to `merge`, and an HKCU policy counts only when neither the HKLM value nor a managed settings file sets a policy.
- The permission merge and the managed conformance report read `allowManagedPermissionRulesOnly` as Claude Code documents it: a later drop-in replaces an earlier value, a quoted `"true"` or `"false"` reads as that Boolean, and any other value that cannot be read counts as on.
- `audit.sh --scopes --block` runs both stages in text mode, and an empty managed drop-in folder no longer counts as a policy.
