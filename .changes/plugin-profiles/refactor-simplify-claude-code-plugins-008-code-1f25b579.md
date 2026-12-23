---
bump: patch
---

### Changed

- Applying a profile checks each required command once and no longer runs its version command when any version will do, and a session starts without reading every installed plugin. What profiles reports and writes is unchanged.
